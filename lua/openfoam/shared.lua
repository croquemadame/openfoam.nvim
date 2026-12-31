-- Restrict external expansion to known executable fragments. The caller
-- checks the including directory first, matching normal quoted includes.
local M={}
function M.fragment(rel)
  if rel=='postProcess.H' or rel=='addCheckCaseOptions.H' or rel=='initContinuityErrs.H' or
     rel=='readDyMControls.H' or rel=='meshCourantNo.H' or rel=='setRootCaseLists.H' or
     rel=='setRootCase.H' or rel=='addRegionOption.H' or rel=='addFunctionObjectOptions.H' or
     rel=='foamDlOpenLibs.H' then return true end
  return rel=='CourantNo.H' or rel=='compressibleCourantNo.H' or
    rel:match('^create[%w_]*%.H$') or rel=='setDeltaT.H' or rel=='setInitialDeltaT.H' or
    rel=='continuityErrs.H' or rel=='readTimeControls.H'
end
function M.resolve(solver,rel,env,dirs,real,readable)
  if not rel:match('^[%w_]+%.H$') then return end
  local function candidate(dir)
    local p=dir..'/'..rel
    if readable(p) then return real(p) end
  end
  for _,dir in ipairs(dirs or {}) do
    local p=candidate(dir)
    if p then return p end
  end
  if not M.fragment(rel) then return end
  local function lookup(src)
    if not src or src=='' then return end
    local base=src..'/finiteVolume/'
    return candidate(base..'lnInclude') or candidate(src..'/dynamicFvMesh/lnInclude')
      or candidate(src..'/OpenFOAM/lnInclude') or candidate(base..'cfdTools/incompressible')
  end
  local project=solver:match('^(.*)/applications/solvers/')
  if project and (project:match('/OpenFOAM[^/]*$') or readable(project..'/etc/bashrc')) then
    local found=lookup(project..'/src')
    if found then return found end
  end
  return lookup(env.FOAM_SRC) or lookup(env.WM_PROJECT_DIR and env.WM_PROJECT_DIR..'/src')
end
return M
