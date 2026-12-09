# Security policy

The scripts and the apps in this repository run as root or as Administrator.
A change that reaches `main` reaches every person who clones the repository,
and every app that installs the next release. This policy says how to report
a vulnerability, how changes reach `main`, and how you can check a release.

## Report a vulnerability

Don't open a public issue. Report the problem in private, in one of these
ways:

- On GitHub, open the **Security** tab of this repository, and click
  **Report a vulnerability**.
- Contact the team through [opsek.io](https://www.opsek.io).

Name the script or the app, the commit or the version, and the steps that
show the problem.

## How changes reach main

An organization ruleset protects `main`:

- Every change comes through a pull request. The ruleset blocks direct
  pushes, force pushes, and the deletion of `main`.
- A pull request needs an approving review. A new push removes the earlier
  approvals. The approval must come from a maintainer other than the person
  who pushed last.
- Maintainers squash merge pull requests. GitHub signs the squash commit with
  its own `web-flow` key. That signature shows that GitHub created the
  commit. It doesn't show who wrote the code, so the reviewer checks the
  author.

### Commit signing

Maintainers sign every commit and every tag with a key that is registered on
their GitHub account. They also turn on vigilant mode in GitHub, under
**Settings** > **SSH and GPG keys** > **Flag unsigned commits as unverified**.
With vigilant mode on, a commit that uses the name of a maintainer without
the signature of that maintainer shows as **Unverified**.

To sign with an SSH key, set up Git:

```bash
git config --global gpg.format ssh
git config --global user.signingkey ~/.ssh/id_ed25519.pub
git config --global commit.gpgsign true
git config --global tag.gpgsign true
```

Then add the same public key on GitHub as a **Signing key**. An
authentication key alone doesn't verify commits. Use your GitHub noreply
address as `user.email`.

### Review a pull request

Before you approve a pull request, check these points:

1. The pull request comes from an account that the team knows.
2. Every commit shows **Verified**, with the key of the account that is named
   as the author. Don't merge an **Unverified** commit, or a commit that uses
   the name of a maintainer but comes from another account.
3. A second maintainer reviews every change to code that runs with elevated
   rights: the scripts in `linux/`, `macos/`, and `windows/`, the elevation
   and restore code of the apps, the update check, and `ReleaseSigningKey` in
   either app.
4. Confirm a change to `ReleaseSigningKey` with the owner of the key, outside
   GitHub.

## Releases

A maintainer creates each release from a tag that is signed with their own
key (`git tag -s`). Each release has a `SHA256SUMS` file and a
`SHA256SUMS.sig` signature, made with a release key on a YubiKey. The apps
refuse an installer that doesn't match these files.
[How the apps check an update](docs/update-verification.md) explains the
checks, and [Release Opsek Hardening](docs/RELEASING.md) gives the steps.

To check a tag by hand, add the public signing keys of the maintainers to an
allowed signers file. Then run:

```bash
git config gpg.ssh.allowedSignersFile ~/.config/git/allowed_signers
git tag -v vX.Y.Z
```
