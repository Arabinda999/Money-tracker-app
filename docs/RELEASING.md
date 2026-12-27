# Releasing Dhan Diary

This document outlines the steps to perform a release using the automated pipeline.

## Prerequisites (One-time Setup)
1. **Keystore**: Ensure you have `release.keystore` generated and backed up securely in two offline locations.
2. **GitHub Secrets**:
   - Go to your repository **Settings > Secrets and variables > Actions**.
   - Add these secrets:
     - `RELEASE_KEYSTORE_BASE64`: The content of your keystore file, base64 encoded.
     - `KEY_PASSWORD`
     - `KEY_ALIAS`
     - `STORE_PASSWORD`
3. **Branch Protection**: 
   - Settings > Branches > Add rule > `main`.
   - Enable **Require a pull request before merging**.
   - Enable **Require status checks to pass before merging** (select `test-and-analyze`).

## Manual Release Steps
1. **Push Tag**: Push a new tag to trigger the release pipeline.
   ```bash
   git tag vX.Y.Z
   git push origin vX.Y.Z
   ```
2. **Manual Local Release (Fallback)**:
   - Run `scripts/release_local.sh` (ensure you have `gh` CLI authenticated via `gh auth login`).
