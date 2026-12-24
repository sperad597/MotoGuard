#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
for tool in xcodegen pod curl shasum; do command -v "$tool" >/dev/null || { echo "Missing $tool"; exit 1; }; done
mkdir -p Models
for k in n s; do
  file="Models/yolov10$k.onnx"
  expected=a77dd863933f184a19e84361c64b788228a7c7dacc2c78939239a96ad3efca3b
  if [ "$k" = s ]; then expected=e2df1b4f5190e1ab4b7305181b2a80eb84ed7cc36d11aee0318781e91b0ad0b8; fi
  if [ ! -f "$file" ]; then
    curl -fLsS --retry 2 "https://huggingface.co/onnx-community/yolov10$k/resolve/main/onnx/model.onnx" -o "$file.part"
    echo "$expected  $file.part" | shasum -a 256 -c -
    mv "$file.part" "$file"
  fi
  echo "$expected  $file" | shasum -a 256 -c -
done
cat >project.yml <<'YAML'
name: MotoLab
targets:
  MotoLab:
    type: application
    platform: iOS
    deploymentTarget: "16.0"
    sources:
      - path: main.m
      - path: Models
        buildPhase: resources
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.example.MotoLab16
        CLANG_ENABLE_OBJC_ARC: YES
        TARGETED_DEVICE_FAMILY: "1"
    info:
      path: Info.plist
      properties:
        NSCameraUsageDescription: 在手機本機測試車輛識別，無錄影或上傳。
        UILaunchScreen: {}
        UISupportedInterfaceOrientations:
          - UIInterfaceOrientationPortrait
    dependencies:
      - sdk: AVFoundation.framework
      - sdk: CoreImage.framework
      - sdk: CoreMedia.framework
      - sdk: CoreVideo.framework
      - sdk: QuartzCore.framework
      - sdk: UIKit.framework
      - sdk: CoreGraphics.framework
YAML
cat >Podfile <<'PODS'
platform :ios, '16.0'
target 'MotoLab' do
  pod 'onnxruntime-objc', '1.22.0'
end
PODS
xcodegen generate
pod install
open MotoLab.xcworkspace
