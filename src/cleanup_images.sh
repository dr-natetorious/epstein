#!/bin/bash

# Get the git repo root (parent of src/)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
DATA_DIR="$REPO_ROOT/data"
IMAGES_DIR="$DATA_DIR/IMAGES"
OCR_DIR="$DATA_DIR/OCR"
LOG_FILE="$DATA_DIR/ocr_log_$(date +%Y%m%d_%H%M%S).txt"

mkdir -p "$OCR_DIR"

echo "========================================"
echo "OCR Batch Processing - Adaptive Mode"
echo "========================================"
echo "Started at: $(date)"
echo ""

# Count total files
total=$(find "$IMAGES_DIR" -type f -name "*.jpg" 2>/dev/null | wc -l)

if [ $total -eq 0 ]; then
    echo "No images found in $IMAGES_DIR"
    exit 1
fi

echo "Found: $total images"
echo "Source: $IMAGES_DIR"
echo "Output: $OCR_DIR"
echo "Parallel jobs: 24"
echo "Timeout: 120 seconds per image"
echo "Log file: $LOG_FILE"
echo ""

# Log start
echo "OCR Processing Started: $(date)" > "$LOG_FILE"
echo "Total images: $total" >> "$LOG_FILE"
echo "" >> "$LOG_FILE"

# Function to process a single image
process_image() {
    img="$1"
    DATA_DIR="$2"
    
    rel_path="${img#$DATA_DIR/IMAGES/}"
    dir_part=$(dirname "$rel_path")
    filename=$(basename "$img" .jpg)
    
    mkdir -p "$DATA_DIR/OCR/$dir_part"
    
    temp_img="/tmp/ocr_${filename}_$$.tiff"
    output="$DATA_DIR/OCR/$dir_part/$filename"
    
    # Detect image dimensions
    info=$(identify -format "%w %h" "$img" 2>/dev/null)
    width=$(echo $info | cut -d' ' -f1)
    height=$(echo $info | cut -d' ' -f2)
    
    # Adaptive preprocessing based on resolution
    if [ $width -gt 2000 ] && [ $height -gt 2000 ]; then
        # High resolution - lighter touch
        convert "$img" \
            -colorspace Gray \
            -type Grayscale \
            -contrast-stretch 2%x98% \
            -sharpen 0x1 \
            -density 300 \
            -depth 8 \
            -background white \
            -alpha off \
            "$temp_img" 2>/dev/null
    else
        # Lower resolution - more aggressive
        convert "$img" \
            -colorspace Gray \
            -type Grayscale \
            -resize 200% \
            -blur 0x0.5 \
            -sharpen 0x1.5 \
            -contrast-stretch 5%x95% \
            -normalize \
            -density 300 \
            -depth 8 \
            -background white \
            -alpha off \
            "$temp_img" 2>/dev/null
    fi
    
    # Run tesseract with 2 minute timeout
    if timeout 120 tesseract "$temp_img" "$output" -l eng --psm 3 --oem 1 txt 2>/dev/null; then
        if [ -s "$output.txt" ]; then
            echo "✓ $rel_path"
            echo "SUCCESS: $rel_path" >> "$DATA_DIR/ocr_process.log"
            rm -f "$temp_img"
            return 0
        else
            echo "⚠ $rel_path (empty)"
            echo "EMPTY: $rel_path" >> "$DATA_DIR/ocr_process.log"
            rm -f "$temp_img"
            return 1
        fi
    else
        echo "✗ $rel_path (timeout or error)"
        echo "TIMEOUT: $rel_path" >> "$DATA_DIR/ocr_process.log"
        rm -f "$temp_img"
        return 1
    fi
}

export -f process_image
export DATA_DIR

# Record start time
start_time=$(date +%s)

# Process in parallel
find "$IMAGES_DIR" -type f -name "*.jpg" | \
    parallel --bar --eta -j 24 --joblog "$DATA_DIR/parallel_joblog.txt" \
    process_image {} "$DATA_DIR"

# Record end time
end_time=$(date +%s)
duration=$((end_time - start_time))
hours=$((duration / 3600))
minutes=$(((duration % 3600) / 60))
seconds=$((duration % 60))

# Count results
success=$(find "$OCR_DIR" -type f -name "*.txt" -size +0 | wc -l)
empty=$(find "$OCR_DIR" -type f -name "*.txt" -size 0 | wc -l)
failed=$((total - success - empty))

# Final summary
echo ""
echo "========================================"
echo "Processing Complete"
echo "========================================"
echo "Success: $success/$total"
echo "Empty: $empty"
echo "Failed: $failed"
echo "Duration: ${hours}h ${minutes}m ${seconds}s"
echo "Average: $((duration / total)) seconds per image"
echo "Output: $OCR_DIR"
echo "Log: $LOG_FILE"
echo "========================================"

# Write summary to log
{
    echo ""
    echo "Processing Complete: $(date)"
    echo "Success: $success/$total"
    echo "Empty: $empty"
    echo "Failed: $failed"
    echo "Duration: ${hours}h ${minutes}m ${seconds}s"
    echo "Average: $((duration / total)) seconds per image"
} >> "$LOG_FILE"