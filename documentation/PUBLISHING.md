# Preparing for GitHub

The package has a README, ignore rules, CPU Python CI workflow, source and data attribution, and SHA-256 manifest. The CI workflow has not been run on GitHub. No remote repository has been created or pushed.

1. Extract the archive; use its root (not the parent directory). Run setup and native acceptance checks. Review `SCIENTIFIC_AUDIT.md` and the source registry.
2. Verify rights to publish all original GLB assets, textures, checkpoints and third-party data; select a repository license only after those checks. Keep the repository private until then.
3. Exclude `.venv`, `.godot`, caches, personal measurements, run logs and credentials. Runtime data remain local; historical test fixtures are included and explicitly identified. Use `git status --short` and review `git diff --cached --stat` before committing.
4. Example commands for an empty, owner-created private repository:

```bash
git init -b main
git add .
git diff --cached --stat
git commit -m 'PINN LAB research project'
git remote add origin <YOUR_REPOSITORY_URL>
git push -u origin main
```

Do not publish the ZIP itself inside the repository. Check GitHub Actions after pushing. Use release assets if distributing a compiled application. No single file in this package exceeds 90 MB.
