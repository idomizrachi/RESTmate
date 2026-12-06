# Repository guidance

## Swift formatting

After every file change, run `xcrun swift-format format --in-place --recursive Package.swift Sources Tests` to format all Swift files in the repository.

## Visual verification

When mockups or design references are available, verify the implemented UI against them before declaring the work complete. Inspect the references, run the app, and compare the rendered interface with the relevant mockups, including layout, spacing, typography, colors, and interaction states. Fix material discrepancies and repeat the comparison. Compilation and unit tests alone do not constitute visual verification. If visual verification cannot be completed, explicitly report what remains unverified and why.
