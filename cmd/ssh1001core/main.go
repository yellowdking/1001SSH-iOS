package main

import "github.com/yellowdking/1001SSH/core/engine"

var globalEngine = engine.NewEngine()

// Built with -buildmode=c-archive for the iOS XCFramework (see c_exports.go).
func main() {}
