#!/bin/bash

# organize_photos.sh - Organize photos from SD card by date
# Usage: ./organize_photos.sh /Volumes/CAMERA1

# Check if source path is provided
if [ $# -eq 0 ]; then
    echo "Usage: $0 <source_path>"
    echo "Example: $0 /Volumes/CAMERA1"
    exit 1
fi

SOURCE_PATH="$1"
DEST_BASE="$HOME/Documents/camera"

# Validate source path
if [ ! -d "$SOURCE_PATH" ]; then
    echo "Error: Source path '$SOURCE_PATH' does not exist or is not a directory"
    exit 1
fi

# Check if required tools are installed
if ! command -v fd &> /dev/null; then
    echo "Error: fd is not installed. Install it with: brew install fd"
    exit 1
fi

if ! command -v exiftool &> /dev/null; then
    echo "Error: exiftool is not installed. Install it with: brew install exiftool"
    exit 1
fi

echo "==========================================="
echo "Photo Organization Script"
echo "Source: $SOURCE_PATH"
echo "Destination: $DEST_BASE"
echo "==========================================="

# Create destination base if it doesn't exist
mkdir -p "$DEST_BASE"

# Count total files to process
echo "Scanning for image files..."
TOTAL_FILES=$(fd -t f -e jpg -e jpeg -e png -e gif -e bmp -e tiff -e tif \
    -e heic -e heif -e raw -e dng -e nef -e cr2 -e cr3 -e arw \
    -e orf -e rw2 -e raf -e srw -e pef . "$SOURCE_PATH" | wc -l | tr -d ' ')

if [ "$TOTAL_FILES" -eq 0 ]; then
    echo "No image files found in $SOURCE_PATH"
    exit 0
fi

echo "Found $TOTAL_FILES image files to process"
echo ""

# Process counter
PROCESSED=0
SKIPPED=0
ERRORS=0

# Process each image file found by fd
while read -r file
do
    # Progress indicator
    PROCESSED=$((PROCESSED + 1))
    echo -n "[$PROCESSED/$TOTAL_FILES] Processing: $(basename "$file")... "
    
    # Get the date from EXIF data (try multiple fields)
    DATE_TAKEN=$(exiftool -s3 -d "%Y/%m/%d" -DateTimeOriginal "$file" 2>/dev/null)
    
    # Fallback to CreateDate if DateTimeOriginal doesn't exist
    if [ -z "$DATE_TAKEN" ] || [ "$DATE_TAKEN" = "-" ]; then
        DATE_TAKEN=$(exiftool -s3 -d "%Y/%m/%d" -CreateDate "$file" 2>/dev/null)
    fi
    
    # Last fallback to FileModifyDate
    if [ -z "$DATE_TAKEN" ] || [ "$DATE_TAKEN" = "-" ]; then
        DATE_TAKEN=$(exiftool -s3 -d "%Y/%m/%d" -FileModifyDate "$file" 2>/dev/null)
    fi
    
    # Skip if we couldn't get any date
    if [ -z "$DATE_TAKEN" ] || [ "$DATE_TAKEN" = "-" ]; then
        echo "SKIPPED (no date found)"
        SKIPPED=$((SKIPPED + 1))
        continue
    fi
    
    # Create destination directory
    DEST_DIR="$DEST_BASE/$DATE_TAKEN"
    mkdir -p "$DEST_DIR"
    
    # Get filename
    FILENAME=$(basename "$file")
    DEST_FILE="$DEST_DIR/$FILENAME"
    
    # Check if file already exists and handle duplicates
    if [ -f "$DEST_FILE" ]; then
        # Compare file sizes to see if it's likely the same file
        SOURCE_SIZE=$(stat -f%z "$file" 2>/dev/null || stat -c%s "$file" 2>/dev/null)
        DEST_SIZE=$(stat -f%z "$DEST_FILE" 2>/dev/null || stat -c%s "$DEST_FILE" 2>/dev/null)
        
        if [ "$SOURCE_SIZE" = "$DEST_SIZE" ]; then
            echo "SKIPPED (already exists with same size)"
            SKIPPED=$((SKIPPED + 1))
            continue
        else
            # Find a unique filename
            COUNTER=1
            BASE="${FILENAME%.*}"
            EXT="${FILENAME##*.}"
            while [ -f "$DEST_DIR/${BASE}_${COUNTER}.${EXT}" ]; do
                COUNTER=$((COUNTER + 1))
            done
            DEST_FILE="$DEST_DIR/${BASE}_${COUNTER}.${EXT}"
            echo -n "(renamed to ${BASE}_${COUNTER}.${EXT}) "
        fi
    fi
    
    # Copy the file (preserve original on SD card)
    if cp -n "$file" "$DEST_FILE" 2>/dev/null; then
        echo "✓"
    else
        echo "ERROR"
        ERRORS=$((ERRORS + 1))
    fi
done < <(fd -t f -e jpg -e jpeg -e png -e gif -e bmp -e tiff -e tif \
    -e heic -e heif -e raw -e dng -e nef -e cr2 -e cr3 -e arw \
    -e orf -e rw2 -e raf -e srw -e pef . "$SOURCE_PATH")

# Final summary
echo ""
echo "==========================================="
echo "Organization Complete!"
echo "Processed: $PROCESSED files"
echo "Skipped: $SKIPPED files"
echo "Errors: $ERRORS files"
echo "Files organized in: $DEST_BASE"
echo "==========================================="

# macOS notification (optional)
if command -v osascript &> /dev/null; then
    osascript -e "display notification \"Processed $PROCESSED photos, Skipped $SKIPPED\" with title \"Photo Import Complete\""
fi
