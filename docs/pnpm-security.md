# pnpm Security Policy

mindwendel installs its frontend packages (Bootstrap, sortablejs, qr-code-styling and others) with [pnpm](https://pnpm.io). The frontend code is in `assets/`, so every pnpm command runs inside `assets/`.

The settings below make it harder for a malicious or vulnerable package to get into mindwendel. They follow the policy of [teammapper](https://github.com/b310-digital/teammapper/blob/main/docs/pnpm-security.md).

## What's enforced

| Safeguard | Where | Why |
|-----------|-------|-----|
| One pinned pnpm release | `"packageManager"` in `assets/package.json` | Corepack runs exactly this pnpm release in local setup, the Docker build and CI. Corepack only reads the field when pnpm runs inside `assets/`. The Node.js of Alpine comes without corepack, so the `Dockerfile` installs corepack 0.36.0 with npm. |
| Installs only from the lockfile | `pnpm install --frozen-lockfile` in `mix setup` and the `Dockerfile` | The install fails when `package.json` and `pnpm-lock.yaml` differ, so no unreviewed version gets in. |
| 7-day wait for new versions | `minimumReleaseAge: 10080` in `assets/pnpm-workspace.yaml` | pnpm refuses a version published less than 7 days ago. The wait gives the registry time to remove a malicious release before mindwendel installs it. To exempt one version, add it to `minimumReleaseAgeExclude:`. |
| Install scripts only from an allowlist | `allowBuilds:` and `strictDepBuilds: true` in `assets/pnpm-workspace.yaml` | An install script can run any code on the machine that installs the package. When a package with an install script is missing from the allowlist, the install fails. No current package has an install script, so the list is empty. |
| Exact versions | `saveExact: true` in `assets/pnpm-workspace.yaml` | `pnpm add` writes `1.2.3`, not `^1.2.3`, so an update only happens when someone chooses it. |
| Forced versions for vulnerable transitive packages | `overrides:` in `assets/pnpm-workspace.yaml` | Fixes a vulnerable package that we don't install directly. See [Adding an override](#adding-an-override). |
| Audit in CI | `check_pnpm_audit` job in `.github/workflows/on_push_branch__execute_ci_cd.yml` | CI fails on a high or critical advisory in the frontend production packages. |
| License check in CI | `dependency_review` job in the same workflow | CI fails on a pull request that adds or changes a package with a license outside the allow-list: MIT, Apache-2.0, BSD-2-Clause, BSD-3-Clause, ISC, 0BSD, CC0-1.0, Unlicense, BlueOak-1.0.0, Zlib, CC-BY-4.0. |
| No Dependabot version updates | `open-pull-requests-limit: 0` in `.github/dependabot.yml` | Frontend updates are made by hand, under the 7-day wait. |

## Dependabot

- **Version updates** for the frontend packages are off.
- **Security updates** stay on. Dependabot opens these pull requests right away, without the 7-day wait. Before you merge one, check on npmjs.com that the fixed version was published at least 7 days ago.
- **Alerts** stay on.

## Running the checks locally

Run these in the development container (`docker compose exec app bash`), inside `assets/`:

```bash
cd assets

# Installs the packages exactly as pnpm-lock.yaml lists them.
pnpm install --frozen-lockfile

# Lists high and critical advisories in the production packages, like the CI job.
pnpm audit --audit-level high --prod
```

## Adding or updating a package

```bash
cd assets

# Adds the package with an exact version and updates pnpm-lock.yaml.
pnpm add <package>@<version>
```

pnpm refuses a version younger than 7 days. Pick an older version or wait. Commit `package.json` and `pnpm-lock.yaml` together.

If the install fails because the package has an install script, decide whether the script is needed:

- Needed: add `<package>: true` to `allowBuilds:` in `assets/pnpm-workspace.yaml`.
- Not needed: add `<package>: false`. pnpm then installs the package without running the script.

## Adding an override

An override forces a safe version of a vulnerable package that another package pulls in.

1. Find the advisory with `pnpm audit` or from a Dependabot alert.
2. Note the vulnerable range, for example `lodash@<4.18.0`.
3. Add an entry to `overrides:` in `assets/pnpm-workspace.yaml`, for example `'lodash@<4.18.0': '>=4.18.0'`. Add a comment with the advisory ID and the package that pulls it in.
4. Run `pnpm install` to update the lockfile, then commit both files.
5. Remove the entry once `pnpm why <package>` shows that the package resolves to a safe version without it.

## Updating pnpm

Change `"packageManager"` in `assets/package.json` to the new release, then run `pnpm install` inside `assets/` and commit both files. pnpm records its own release in `pnpm-lock.yaml`.
