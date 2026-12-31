# openfoam.nvim

Follow C++ definitions across OpenFOAM solver fragments and inline library headers in Neovim. For example, jump from `pEqn.H` to the declaration of `UEqn` in another file, or inspect `TimeStateI.H` in the context of `TimeState.H` without opening a solver.

**Requirements** — Neovim 0.11+, clangd and, for real projects, an active OpenFOAM environment with suitable compilation databases. Keep your normal clangd integration for navigation from library source files. Universal Ctags is optional. The small example runs without OpenFOAM.

If your course profile already provides `:FoamStart`, skip installation.

Browse and edit the actual solver and fragment files while a separate clangd process analyzes an in-memory C++ source containing their combined text. No generated solver is written. Normal Neovim saves write the original file being edited. Try the example before editing a real solver.

## Quick check

For the full local suite, run `bash tests/run.sh` with a C++17 compiler and clangd on PATH. The separate `tests/course.lua` checks an installed course image. See [standalone navigation](standalone.md) for the library workflow and `:help openfoam.nvim` for the commands.


From this directory, with Neovim 0.11+ and clangd available in Mason or PATH:

```sh
nvim --headless -u NONE -i NONE -n -l tests/live.lua
```

The live test bypasses your init.lua, navigates the example, introduces a syntax error in memory, checks the mapped error and verifies a shifted definition. It exits without saving. For a manual trial without installation run:

```sh
nvim -u NONE -i NONE -n --cmd 'set runtimepath^=.' -c "lua require('openfoam').setup()" example/miniFoam.C
```

## Install with lazy.nvim

Add this entry to the plugin list in your personal profile. Choose one installation method. If you already have a local spec for this plugin, replace it before using the remote version.

```lua
{
  "croquemadame/openfoam.nvim",
  lazy = false,
  main = "openfoam",
  opts = {},
}
```

## Local lazy.nvim installation

Keep the extracted directory at `~/.local/share/openfoam.nvim`. Add this entry to your existing Lazy plugin list (or use the whole block in a Lua file imported by Lazy). The directory must contain lua/openfoam/init.lua directly.

```lua
return {
  {
    dir = vim.fn.expand("~/.local/share/openfoam.nvim"),
    name = "openfoam.nvim",
    lazy = false,
    config = function()
      require("openfoam").setup()
    end,
  },
}
```

Restart Neovim with your OpenFOAM environment active and open the solver first:

```sh
nvim "$FOAM_SOLVERS/incompressible/simpleFoam/simpleFoam.C"
```

Open a .C file with main() in a directory with Make/files or under applications/solvers. Use :FoamStart from another solver .C file for manual activation. :FoamStatus lists mapped files and diagnostic counts. If a different solver activates, it replaces the previous context. Use :FoamStop to pause automatic activation, remove the scope mappings and stop its dedicated clangd. :FoamStart resumes. Remove the Lazy entry and restart for full removal.

## Try navigation

* Press gd at the include of pEqn.H, then on UEqn. Expect UEqn.H at its original line number.
* In UEqn.H, use gd on a use of tUEqn. K displays type information. Ctrl-O returns through the jump list. :FoamSolver jumps to the solver.
* Standard mappings remain available outside the mapped files and active OpenFOAM library headers. Only gd and K use the combined source. Other operations including rename, completion, references and formatting remain under your existing configuration. Avoid semantic refactoring based on standalone header analysis.

## Editing

The plugin reads loaded buffers before disk, including unsaved edits. It rebuilds after a short pause. :FoamRefresh forces a refresh, including after external changes to unloaded files. Reload changed files already open in Neovim before refreshing. Fragment diagnostics come from the hidden buffer. The existing clangd named clangd has its push and default pull diagnostics disabled for mapped fragments while active. The solver keeps normal diagnostics. Other linters may still report errors. The plugin does not save files. If regeneration fails or the language server stops responding, use :FoamStop followed by :FoamStart in the solver.

Optional settings inside setup:
```lua
require('openfoam').setup({
  auto = true, diagnostics = true, inline_diagnostics = true, max_depth = 10, debounce_ms = 180,
  -- cmd = { '/absolute/path/to/clangd', '--background-index=false' },
})
```

With diagnostics=false, diagnostic routing and suppression are off. The default command prefers stdpath('data')/mason/bin/clangd, then PATH. Custom flags of your regular clangd are not inherited. The hidden source has a synthetic .C filename in the solver directory. Keep compile_commands.json nearby for clangd command inference.

## Boundaries and checks

The scanner handles conventional main(...) declarations and literal quoted local .H directives inside main, recursively within the solver directory. Local files take precedence. For CourantNo.H the plugin also checks finiteVolume/lnInclude and finiteVolume/cfdTools/incompressible in the solver installation or the active OpenFOAM environment. It resolves symlinks to the source file. For other shared executable fragments, set fragment_dirs to an ordered list of absolute directories in setup. Only use narrow directories containing fragments you want expanded. This is not a compiler include-path resolver. It uses the first occurrence of a repeated file, leaving subsequent occurrences to the compiler. gd from repeated include lines opens the same file in the first mapped context. It is not a full C++ preprocessor. Conditional branches, complex macros, raw strings, repeated includes and unusual relative paths can produce ambiguous scope. It reads only the on-disk contents of dependencies outside the mapped graph. Diagnostic locations for a previous edit can appear briefly while clangd reparses. Only one solver is active at a time. No Docker or course profile changes are required.

The graph tests can be run from the plugin root with `nvim --headless -u NONE -i NONE -n -l tests/check.lua`. The development environment ran Lua graph tests and compiled both original and expanded example sources using GCC. Live editor and clangd tests require a separate environment.

## Library navigation

Start Neovim with the OpenFOAM shell environment active. Open the solver first. This revision additionally looks up quoted create*.H, CourantNo.H, compressibleCourantNo.H, setDeltaT.H, setInitialDeltaT.H, continuityErrs.H and readTimeControls.H in the matching solver compilation database entry. Shared fragments also include postProcess.H, addCheckCaseOptions.H, initContinuityErrs.H, readDyMControls.H, meshCourantNo.H, setRootCaseLists.H, setRootCase.H, addRegionOption.H, addFunctionObjectOptions.H, foamDlOpenLibs.H. It handles common Unix -iquote, -I and -isystem paths. Shell commands are never executed. It falls back to finiteVolume, dynamicFvMesh and OpenFOAM lnInclude directories. It does not interpret response files, all shell syntax or conditional branches. The first mapped occurrence supplies the editing context.

For .H files under the active OpenFOAM src tree, gd and K use an additional hidden source on demand. For FooI.H, the plugin looks for a sibling Foo.H that directly includes it, and inserts the inline definitions there. Otherwise the header is viewed by itself. The synthetic .C file is beside the solver and depends on clangd inferring its flags. Relative includes unavailable via those flags, macros and dependent template members may still fail. For FooI.H with a matching parent, the plugin maps diagnostics from the parent view after a versioned clangd response. Errors in the parent itself leave native diagnostics active. Only one library view is active at a time. Switching views or stopping the plugin restores the previous clangd display. Other linters remain active. Use inline_diagnostics=false to keep navigation and native diagnostics. The command :FoamStatus shows the current mode, stored diagnostic counts by namespace, and solver messages. Disabled diagnostics can remain in vim.diagnostic.get(0). Use library_headers=false in setup to opt out. :FoamStatus shows the last header context and number of command-line search paths. :FoamStop restores ordinary mappings.

For pimpleFoam, try gd on mesh, phi and runTime in CourantNo.H, then K or gd on a member use inside a library inline header. In a library buffer use :verbose nmap gd to verify the scope mapping. Reopen Neovim after replacing the plugin. Run tests/headers.lua like tests/check.lua for the additional unit tests.

## Acknowledgments

This project was inspired by [clangd-preamble.nvim](https://github.com/sr-tream/clangd-preamble.nvim),
developed by [sr-tream](https://github.com/sr-tream), which addresses the
challenges of using clangd with non-self-contained C and C++ headers.

Its approach to reconstructing compilation context and remapping language
server responses motivated the development of an OpenFOAM-specific solution.

\`openfoam.nvim\` extends this idea through an independent implementation
tailored to OpenFOAM's extensive use of executable header fragments,
nested includes, inline template definitions and solver-specific
compilation contexts.

We gratefully acknowledge the original author's contribution.

## License

[MIT](LICENSE)
