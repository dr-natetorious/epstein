#!/bin/bash

DATA_DIR="/apps/git/epstein/data"

# Test on your uploaded samples
test_files=(
    "$DATA_DIR/IMAGES/001/HOUSE_OVERSIGHT_010512.jpg"
    "$DATA_DIR/IMAGES/001/HOUSE_OVERSIGHT_010832.jpg"
    "$DATA_DIR/IMAGES/001/HOUSE_OVERSIGHT_011218.jpg"
    "$DATA_DIR/IMAGES/001/HOUSE_OVERSIGHT_011354.jpg"
)

for img in "${test_files[@]}"; do
    filename=$(basename "$img" .jpg)
    echo "================================"
    echo "Processing: $filename"
    echo "================================"
    
    temp_img="/tmp/ocr_${filename}.tiff"
    output="/tmp/ocr_${filename}"
    
    # Detect if it's a table/spreadsheet by checking line density
    line_count=$(convert "$img" -colorspace Gray -edge 1 -threshold 50% -format "%c" histogram:info:- 2>/dev/null | grep "black" | awk '{print $1}')
    
    # For clean documents (transcripts) - minimal processing
    if convert "$img" -format "%[mean]" info: | awk '{exit ($1 > 200) ? 0 : 1}' 2>/dev/null; then
        echo "Detected: Clean document - minimal processing"
        convert "$img" \
            -colorspace Gray \
            -normalize \
            -density 300 \
            -depth 8 \
            "$temp_img"
        
        tesseract "$temp_img" "$output" -l eng --psm 3 --oem 1 txt 2>/dev/null
    else
        # For book scans or low quality - aggressive processing
        echo "Detected: Book/low quality - aggressive processing"
        convert "$img" \
            -colorspace Gray \
            -resize 300% \
            -blur 0x0.5 \
            -sharpen 0x1.5 \
            -contrast-stretch 5%x95% \
            -normalize \
            -density 300 \
            -depth 8 \
            "$temp_img"
        
        tesseract "$temp_img" "$output" -l eng --psm 3 --oem 1 txt 2>/dev/null
    fi
    
    echo ""
    echo "First 20 lines:"
    head -50 "$output.txt"
    echo ""
    echo "Line count: $(wc -l < "$output.txt")"
    echo ""
done