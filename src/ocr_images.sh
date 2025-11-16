#!/bin/bash

# Get the git repo root (parent of src/)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
DATA_DIR="$REPO_ROOT/data"
LOG_FILE="$DATA_DIR/ocr_log_$(date +%Y%m%d_%H%M%S).txt"

# Create the OCR output directory
mkdir -p "$DATA_DIR/OCR"

# Count total files
total=$(find "$DATA_DIR/IMAGES" -type f -name "*.jpg" 2>/dev/null | wc -l)

if [ $total -eq 0 ]; then
    echo "No images found in $DATA_DIR/IMAGES"
    exit 1
fi

echo "========================================"
echo "OCR Batch Processing"
echo "========================================"
echo "Found: $total images"
echo "Source: $DATA_DIR/IMAGES"
echo "Output: $DATA_DIR/OCR"
echo "Parallel jobs: 24 (all cores)"
echo "Log file: $LOG_FILE"
echo "========================================"
echo "Started at: $(date)"
echo ""

# Log start time
echo "OCR Processing Started: $(date)" > "$LOG_FILE"
echo "Total images: $total" >> "$LOG_FILE"
echo "" >> "$LOG_FILE"

# Function to process a single image
process_image() {
    img="$1"
    DATA_DIR="$2"
    
    # Extract paths relative to IMAGES/
    rel_path="${img#$DATA_DIR/IMAGES/}"
    dir_part=$(dirname "$rel_path")
    filename=$(basename "$img" .jpg)
    
    # Create output directory
    mkdir -p "$DATA_DIR/OCR/$dir_part"
    
    # Run tesseract with timeout (30 sec per image)
    if timeout 30 tesseract "$img" "$DATA_DIR/OCR/$dir_part/$filename" -l eng --psm 3 txt 2>/dev/null; then
        echo "✓ $rel_path"
        echo "SUCCESS: $rel_path" >> "$DATA_DIR/ocr_process.log"
        return 0
    else
        echo "✗ $rel_path"
        echo "FAILED: $rel_path" >> "$DATA_DIR/ocr_process.log"
        return 1
    fi
}

export -f process_image
export DATA_DIR

# Record start time
start_time=$(date +%s)

# Process images in parallel - use all 24 cores
find "$DATA_DIR/IMAGES" -type f -name "*.jpg" | \
    parallel --bar --eta -j 24 --joblog "$DATA_DIR/parallel_joblog.txt" \
    process_image {} "$DATA_DIR"

# Record end time
end_time=$(date +%s)
duration=$((end_time - start_time))
hours=$((duration / 3600))
minutes=$(((duration % 3600) / 60))
seconds=$((duration % 60))

# Count results
success=$(find "$DATA_DIR/OCR" -type f -name "*.txt" | wc -l)
failed=$((total - success))

# Final summary
echo ""
echo "========================================"
echo "Processing Complete"
echo "========================================"
echo "Completed: $success/$total"
if [ $failed -gt 0 ]; then
    echo "Failed: $failed"
fi
echo "Duration: ${hours}h ${minutes}m ${seconds}s"
echo "Output directory: $DATA_DIR/OCR"
echo "Log file: $LOG_FILE"
echo "========================================"

# Write summary to log
{
    echo ""
    echo "Processing Complete: $(date)"
    echo "Success: $success/$total"
    echo "Failed: $failed"
    echo "Duration: ${hours}h ${minutes}m ${seconds}s"
} >> "$LOG_FILE"