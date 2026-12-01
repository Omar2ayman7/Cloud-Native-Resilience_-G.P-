# FreshCart CI with GitHub Container Registry (GHCR)

This change implements CI only. It does not change the running Minikube cluster,
deploy an image, or implement automatic rollback.

## Local validation (30 November 2026)

Prepared against upstream commit `795e6cc7da76c02babeac9c9c7961d589b790d16`.
All 29 Angular tests in 28 files pass after repairing missing test providers,
supplying the Card test's required input, and replacing the stale Angular starter
title assertion with a route-rendering test. No tests were disabled.
The production build passes with existing CSS and bundle-size warnings.
All 55 backend source modules pass `node --check`; all six backend lockfiles
install successfully with `npm ci`. Actionlint 1.7.7 accepts the workflow.
These local checks ran on Windows with Node 24.22.3; CI and Docker use Node 22.
Docker engine access is unavailable in the preparation session, so Docker builds
and container smoke checks are configured but have not been executed here.
The GHCR revision has also passed Actionlint and patch validation. Application
code is unchanged since the passing build and tests; those checks were not rerun
just for a registry configuration change.
No GitHub run, GHCR push, Kubernetes deployment, or rollback is claimed.

## Checks and publishing

- Pull requests: install locked dependencies, run Angular tests and a production
  build, check all backend JavaScript modules, then build and smoke-test all seven images.
- Pushes to `main`: run the same gates and publish each tested image to GHCR.
- Manual runs: run the same checks; publishing happens only on `main`.
- Every image uses `sha-<full Git commit>` as its tag. No mutable `latest` tag is published.
- A failure stops that job. There is no `continue-on-error` or silent test skipping.
- Backend syntax checks and HTTP startup smoke checks are not full unit or
  database integration tests. The smoke check uses dummy configuration and never
  makes a real payment or uses the project's Supabase credentials.
- The gateway smoke check also verifies the CORS preflight for `http://localhost:4200`.
- Image jobs run independently. If one fails after others publish, the run fails;
  partial image tags are not a deployable release. Future CD must require the
  whole `CI complete` check to succeed before promoting any SHA.

## GHCR authentication and ownership

No Docker Hub account, registry variable, or manually created publishing token is
needed. GitHub automatically supplies `GITHUB_TOKEN`. The image job has
`contents: read` and `packages: write`; the other jobs have only `contents: read`.
The login and push steps run only for non-PR events on `main`. Pull requests
build and test without signing in to the registry.

Images are labelled with the source repository and source commit. The workflow
lowercases `GITHUB_REPOSITORY_OWNER` and publishes the tested local image as:

`ghcr.io/<repository-owner>/freshcart-<service>:sha-<full-commit>`

| Where the workflow runs | Image namespace |
| --- | --- |
| `Omar2ayman7/Cloud-Native-Resilience_-G.P-` | `ghcr.io/omar2ayman7/` |
| A fork owned by `Mohmeddyaser` | `ghcr.io/mohmeddyaser/` |

Being a collaborator does not change the image namespace to the collaborator's
account. Do not hard-code a different account: the workflow token may not be
allowed to publish there.

The seven packages are `freshcart-frontend`, `freshcart-gateway`, `freshcart-auth`,
`freshcart-product`, `freshcart-cart`, `freshcart-order`, and `freshcart-payment`.
They are created by the first successful push; you do not create them manually.
This workflow does not need JWT, Supabase, Stripe, or kubeconfig secrets.

## Package visibility and cost

New GHCR packages are private by default, even when the source repository is
public. After first publication, the package owner can open each package's
Settings and choose Public for this public project. Public GHCR images can be
pulled by Minikube without registry credentials. The workflow does not change
package visibility automatically. If images must remain private, configure a
separate read-only image-pull credential in Kubernetes; never put it in Git.

As verified on 30 November 2026, GitHub documents GHCR container storage and
bandwidth as currently free. GitHub Actions billing is a separate policy; review
the account's Actions allowance if using a private repository or paid runners.

References:
- https://docs.github.com/en/packages/working-with-a-github-packages-registry/working-with-the-container-registry
- https://docs.github.com/en/billing/concepts/product-billing/github-packages
- https://docs.github.com/en/actions/tutorials/publish-packages/publish-docker-images

## GitHub access and first run

The repository owner or an authorized collaborator must push the branch and
configure Actions settings. Review changes on a pull request before merging.
Use `CI complete` as the required status check in the branch protection rule.
Allow the workflow and the Docker actions in repository Actions settings. On a
fork, enable Actions if GitHub has disabled them by default. For a package that
already exists, grant this repository Actions write access to that package if
permissions were not inherited. Use the normal workflow token; a personal token
should not be needed for this same-repository publishing setup.

## CD follow-up

The next stage will update image references in Git only after the entire CI run
succeeds. Argo CD inside the cluster can then sync the manifests. A GitHub-hosted
runner does not directly access the laptop's private Minikube API.

Health verification and rollback require a separately implemented CD policy.
Argo CD auto-sync alone is not an automatic rollback policy. With GitOps, revert
the failed image-reference change in Git (or implement progressive delivery with
Argo Rollouts) rather than relying only on a live `kubectl rollout undo` that
auto-sync could overwrite. The deliberately deferred Payment setup must also be
accounted for before requiring the whole application to become Healthy.
