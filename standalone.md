# Standalone library navigation

Open a library implementation such as fvMesh.C and jump to an inline method. The plugin activates on entering a matching inline header, even if no solver has been opened. It looks under FOAM_SRC or WM_PROJECT_DIR/src, resolves symbolic links and checks for a sibling Foo.H with a direct quoted include of FooI.H. If there is no match, regular clangd remains in control.

The synthetic source lives in memory beside the parent. Its flags depend on clangd discovering a suitable compile command there. The parent must parse for diagnostic routing to switch. Check :FoamStatus for standalone inline header and parent context. The previous solver behavior is preserved while a solver is active. Only one standalone parent view is active at a time. Disable automatic standalone handling with standalone_inline=false in setup or pause with :FoamStop.

tests/standalone.lua uses mocked editor APIs. tests/course.lua requires the configured course image and a sourced OpenFOAM-v2606 environment. The release script runs the latter inside temporary containers.
