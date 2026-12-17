<#
.SYNOPSIS
    Converts a PNG image to a multi-resolution Windows .ico file for the Levee project.

.DESCRIPTION
    This script takes L.png as source, creates the target directory if needed,
    and generates a multi-resolution .ico file with standard sizes (16, 32, 48, 64, 128, 256)
    while maintaining full alpha transparency using System.Drawing assemblies.

.PARAMETER SourcePath
    Path to the source L.png file. Defaults to "L.png" in current directory.

.PARAMETER TargetDir
    Target directory for the output .ico file. Defaults to ".\Levee\assets\icons".

.PARAMETER OutputName
    Name of the output .ico file. Defaults to "L.ico".

.EXAMPLE
    .\ConvertToIco.ps1

.EXAMPLE
    .\ConvertToIco.ps1 -SourcePath "C:\Images\L.png" -TargetDir "C:\Levee\assets\icons"
#>

param(
    [string]$SourcePath = "L.png",
    [string]$TargetDir = ".\Levee\assets\icons",
    [string]$OutputName = "L.ico"
)

# Load required .NET assemblies
Add-Type -AssemblyName System.Drawing

# Resolve full paths
$SourceFullPath = Resolve-Path $SourcePath -ErrorAction SilentlyContinue
$TargetFullDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($TargetDir)
$OutputFullPath = Join-Path $TargetFullDir $OutputName

Write-Host "Levee PNG to ICO Converter" -ForegroundColor Cyan
Write-Host "=============================" -ForegroundColor Cyan

# Validate source image exists
if (-not $SourceFullPath) {
    Write-Error "Source image not found: $SourcePath"
    Write-Host "Please ensure L.png exists in the current directory or provide the correct path with -SourcePath parameter."
    exit 1
}

Write-Host "Source: $($SourceFullPath.Path)" -ForegroundColor Green
Write-Host "Target Directory: $TargetFullDir" -ForegroundColor Green
Write-Host "Output: $OutputFullPath" -ForegroundColor Green

# Create target directory if it doesn't exist
if (-not (Test-Path $TargetFullDir)) {
    New-Item -ItemType Directory -Path $TargetFullDir -Force | Out-Null
    Write-Host "Created directory: $TargetFullDir" -ForegroundColor Yellow
} else {
    Write-Host "Directory exists: $TargetFullDir" -ForegroundColor Green
}

# Standard icon sizes for Windows .ico files
$IconSizes = @(16, 32, 48, 64, 128, 256)

try {
    # Load the source image
    $SourceImage = [System.Drawing.Image]::FromFile($SourceFullPath.Path)
    Write-Host "Loaded source image: $($SourceImage.Width)x$($SourceImage.Height)" -ForegroundColor Green

    # Create a list to hold all resized bitmaps
    $Bitmaps = @()

    foreach ($Size in $IconSizes) {
        # Create new bitmap with the target size
        $Bitmap = New-Object System.Drawing.Bitmap($Size, $Size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)

        # Set high quality rendering
        $Graphics = [System.Drawing.Graphics]::FromImage($Bitmap)
        $Graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $Graphics.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
        $Graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $Graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

        # Clear with transparent background
        $Graphics.Clear([System.Drawing.Color]::Transparent)

        # Draw the source image resized
        $Rect = New-Object System.Drawing.Rectangle(0, 0, $Size, $Size)
        $Graphics.DrawImage($SourceImage, $Rect)
        $Graphics.Dispose()

        $Bitmaps += $Bitmap
        Write-Host "  Generated $($Size)x$($Size)" -ForegroundColor Cyan
    }

    # Write the multi-resolution .ico file
    Write-Host "Writing multi-resolution .ico file..." -ForegroundColor Yellow

    # Create file stream manually
    $FileStream = New-Object System.IO.FileStream($OutputFullPath, [System.IO.FileMode]::Create)
    $Writer = New-Object System.IO.BinaryWriter($FileStream)

    try {
        # Write ICO header (6 bytes)
        $Writer.Write([System.UInt16]0)    # Reserved (0)
        $Writer.Write([System.UInt16]1)    # Type (1 = ICO)
        $Writer.Write([System.UInt16]$Bitmaps.Count)  # Number of images

        # Calculate offset for image data (after headers)
        $HeaderSize = 6 + ($Bitmaps.Count * 16)  # 6 byte header + 16 bytes per entry
        $CurrentOffset = $HeaderSize

        # First pass: Write directory entries
        foreach ($Bitmap in $Bitmaps) {
            $Width = if ($Bitmap.Width -eq 256) { [byte]0 } else { [byte]$Bitmap.Width }
            $Height = if ($Bitmap.Height -eq 256) { [byte]0 } else { [byte]$Bitmap.Height }

            $Writer.Write($Width)        # Width (0 = 256)
            $Writer.Write($Height)       # Height (0 = 256)
            $Writer.Write([byte]0)       # Color count (0 = no palette)
            $Writer.Write([byte]0)       # Reserved
            $Writer.Write([System.UInt16]1)     # Color planes
            $Writer.Write([System.UInt16]32)    # Bits per pixel (32 = ARGB)

            # Save bitmap to memory stream to get size
            $Ms = New-Object System.IO.MemoryStream
            $Bitmap.Save($Ms, [System.Drawing.Imaging.ImageFormat]::Png)
            $ImageBytes = $Ms.ToArray()
            $Ms.Dispose()

            $Writer.Write([System.UInt32]$ImageBytes.Length)   # Image size in bytes
            $Writer.Write([System.UInt32]$CurrentOffset)       # Offset of image data

            $CurrentOffset += $ImageBytes.Length
        }

        # Second pass: Write image data
        foreach ($Bitmap in $Bitmaps) {
            $Ms = New-Object System.IO.MemoryStream
            $Bitmap.Save($Ms, [System.Drawing.Imaging.ImageFormat]::Png)
            $ImageBytes = $Ms.ToArray()
            $Ms.Dispose()

            $Writer.Write($ImageBytes)
        }

        $Writer.Flush()
    }
    finally {
        # Clean up writer and stream
        $Writer.Dispose()
        $FileStream.Dispose()
    }

    # Clean up bitmaps
    foreach ($Bitmap in $Bitmaps) {
        $Bitmap.Dispose()
    }
    $SourceImage.Dispose()

    Write-Host "Success!" -ForegroundColor Green
    Write-Host "Created: $OutputFullPath" -ForegroundColor Green
    Write-Host "Sizes included: $($IconSizes -join ', ') pixels" -ForegroundColor Cyan
    Write-Host "Alpha transparency: Maintained" -ForegroundColor Cyan

    # Verify file exists and show size
    $FileInfo = Get-Item $OutputFullPath
    Write-Host "File size: $($FileInfo.Length) bytes" -ForegroundColor Green

} catch {
    Write-Error "Error converting image: $_"
    exit 1
}