# pre-commit-hooks

Hooks for [pre-commit](https://pre-commit.com/).

## Hooks

### pre-publish-review

Before a push, asks an AI agent whether the commits about to be published (diff, messages, author)
are fine to make public. If the agent says no, the push stops and the reasons are shown.
If the review can't run (CLI missing, call failed, answer unreadable), the push also stops.
The question is in [`pre-publish-review/prompt.md`](pre-publish-review/prompt.md).

Add to a repository's `.pre-commit-config.yaml`:

```yaml
default_install_hook_types: [pre-commit, pre-push]
default_stages: [pre-commit]

repos:
  - repo: https://github.com/yu-fukunaga/pre-commit-hooks
    rev: <tag>
    hooks:
      - id: pre-publish-review
```

Then run `pre-commit install`.

Choose the agent with `args` (default `claude`). Only these names are accepted:

| `--agent` | Runs | Requires |
| --- | --- | --- |
| `claude` | Claude Code with no tools | `claude` CLI, signed in |

```yaml
      - id: pre-publish-review
        args: [--agent, claude]
```

The model is each CLI's default.

To push anyway: `SKIP=pre-publish-review git push`.

## Releasing

All hooks share one version, with tags like `v0.1.0`.
Each push to `main` runs [`release.yml`](.github/workflows/release.yml).
It looks at the pull requests merged since the last tag:
if any came from a `feat/*` branch, it bumps the minor version, otherwise the patch version.
Pull requests from `docs/*` and `dependabot/*` branches don't count.
Then it makes the tag and a GitHub Release.

## Adding a hook

Create `<hook-id>/hook.sh` and add an entry with the same `id` to `.pre-commit-hooks.yaml`.
