
rm -rf mymetal.app

mkdir -p mymetal.app/Contents/MacOS

clang -arch x86_64 -arch arm64 -o mymetal.app/Contents/MacOS/mymetal window.m ../../mathlib/MathLibrary.m -framework Cocoa -framework MetalKit -framework Metal

