# Hindi and Arabic samples

HTML pages for checking non-Latin text (PLAN.md, Phase 4). They are printed
to PDF with Microsoft Edge, which shapes the text properly (Devanagari
conjuncts, joined Arabic letters). The PDFs embed Windows fonts, so they go in
the git-ignored `test_assets/private/`, not in the repo.

```bash
EDGE="/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe"
for n in hindi arabic; do
  "$EDGE" --headless --disable-gpu --no-pdf-header-footer \
    --print-to-pdf="$(cygpath -w "$PWD/test_assets/private/$n.pdf")" \
    "file:///$(cygpath -m "$PWD/tool/script-samples/$n.html")"
done
```

Results from 2026-12-01 are in `docs/decisions.md` (Phase 4, part C).
