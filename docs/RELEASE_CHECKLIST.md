# Release Checklist

- [ ] no nested `.git` directories remain in copied source trees
- [ ] no `build/`, `out/`, or local benchmark outputs are tracked
- [ ] no author-machine absolute paths remain in public-facing scripts or docs
- [ ] build succeeds through `scripts/build_release.sh`
- [ ] smoke test succeeds through `scripts/run_smoke_test.sh`
- [ ] comparison wrappers fail clearly when a baseline or dataset path is missing
- [ ] tracked result files in `results/` are present and documented
- [ ] dataset policy is documented in `docs/DATASETS.md`
- [ ] baseline policy is documented in `baselines/README.md` and `docs/COMPARISON.md`
- [ ] upload to GitHub is deferred until final local verification is complete
