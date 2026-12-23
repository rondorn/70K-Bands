#!/bin/bash
# Script to build and run RWMF Bands app

echo "🤘 Building RWMF Bands app..."
./gradlew assembleRmfbandsDebug

if [ $? -eq 0 ]; then
    echo "✅ Build successful! Installing on device/emulator..."
    adb install -r app/build/outputs/apk/rmfbands/debug/app-rmfbands-debug.apk

    if [ $? -eq 0 ]; then
        echo "🚀 Launching RWMF Bands app..."
        adb shell am start -n com.rdorn.rmfbands/.showBands
        echo "✅ RWMF Bands app launched!"
    else
        echo "❌ Installation failed"
    fi
else
    echo "❌ Build failed"
fi
