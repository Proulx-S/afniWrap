# afniWrap

MATLAB wrappers for AFNI command-line programs — the single, canonical home for
AFNI wrappers used across Seb's analysis pipelines.

## Scope

- **In:** thin MATLAB wrappers around AFNI programs (`3d*`, `align_epi_anat.py`, …).
- **Out:** design/stimulus management and non-AFNI utilities — those stay in their
  own repos.

## How this repo is populated (gradual migration)

Wrappers are migrated here **on demand, not in bulk**. Whenever an AFNI wrapper in
the **sunsetted** `bassWrap-func` or `bassWrap-reg` repos is next *used or modified*,
copy it into `afniWrap` and do all further work from here. Over time this repo
becomes the only place AFNI wrappers live.

### Superseded (sunsetted — do not add new work there)

- [`bassWrap-func`](https://github.com/Proulx-S/bassWrap-func) — AFNI design setup / stimulus design management
- [`bassWrap-reg`](https://github.com/Proulx-S/bassWrap-reg) — AFNI registration wrappers

### Wrappers living here

- **`afni_genXmat.m`** — generate a `3dDeconvolve` design matrix without fitting any
  data (`-nodata` + `-x1D_stop`) and read it back into MATLAB. Authored here (new),
  not migrated. It is the single AFNI call in the native-MATLAB OLS deconvolution
  workflow (`vfMRItools/fitGlmOls`, `glmFtest`, `getTentResp`, `getVolRespOls`), which
  replaces the sunsetted `bassWrap-func` 3dDeconvolve fit/stat wrappers: AFNI builds
  the design matrix, MATLAB does the fit and all statistics.

### Migrated wrappers

_(none yet — this list grows as functions are pulled over)_
