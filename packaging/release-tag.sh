#!/usr/bin/env bash
# Resolve the version before packaging without publishing a tag before tests pass.
set -euo pipefail
pattern='^v(0|[1-9][0-9]*)[.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*)$'

if [[ ${GITHUB_REF:-} == refs/tags/* ]]; then
    tag=${GITHUB_REF#refs/tags/}
    [[ $tag =~ $pattern ]] || { echo "Invalid release tag: $tag" >&2; exit 1; }
    [[ $(git rev-parse "refs/tags/$tag^{commit}") == "$(git rev-parse HEAD)" ]]
elif [[ ${GITHUB_REF:-} == refs/heads/main ]]; then
    # A retry or a simultaneous branch and tag push must reuse the same version.
    tag=$(git tag --points-at HEAD --sort=-version:refname | awk -v re="$pattern" '$0 ~ re && !seen++')
    if [[ -z $tag ]]; then
        latest=$(git tag --merged HEAD --sort=-version:refname | awk -v re="$pattern" '$0 ~ re && !seen++')
        latest=${latest:-v0.0.0}
        tag="${latest%.*}.$((${latest##*.} + 1))"
    fi
else
    echo "Releases require main or a version tag" >&2
    exit 1
fi
printf '%s\n' "$tag"
