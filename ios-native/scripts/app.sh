#!/bin/zsh
# scripts/app.sh build|test [xcodebuild args]   compact output
cd "${0:A:h}/.."
DEST=${DEST:-"platform=iOS Simulator,name=iPhone 18 Pro"}
DD=${DD:-$PWD/DerivedData}
xcodebuild ${1:-build} -project Barbell.xcodeproj -scheme Barbell -destination "$DEST" -derivedDataPath "$DD" ${@:2} 2>&1 | grep -E "error:|warning: |BUILD|TEST |Test Case.*(failed|passed)|✘|✔ Test run|XCTAssert|Executed" | grep -v "appintentsmetadata" | sort -u | cut -c1-330 | head -${LINES_MAX:-60}
