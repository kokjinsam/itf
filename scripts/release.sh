#!/usr/bin/env bash
set -Eeuo pipefail

package='itf'
repository='kokjinsam/itf'

finish() {
  exit_code=$?
  if ((exit_code != 0)); then
    printf 'release: stopped; manual recovery is required before another release attempt\n' >&2
  fi
  exit "$exit_code"
}
trap finish EXIT

fail() {
  printf 'release: %s\n' "$*" >&2
  return 1
}

require_selected_version() {
  name=$1
  expected=$2
  selected=$(asdf current "$name" | awk -v name="$name" '$1 == name { print $2; exit }')
  [[ "$selected" == "$expected" ]] || fail "$name $expected must be selected; found ${selected:-nothing}"
}

require_pinned_toolchain() {
  command -v asdf >/dev/null || fail 'asdf 0.16.5 is required'
  [[ "$(asdf --version)" == 'asdf version 0.16.5' ]] || fail "asdf 0.16.5 is required; found $(asdf --version)"
  require_selected_version erlang 27.0
  require_selected_version elixir 1.20.0-otp-27
  require_selected_version java 'temurin-17.0.20+8'
  require_selected_version rust 1.85.0
  require_selected_version just 1.54.0
  require_selected_version apalache 0.58.3
  require_selected_version github-cli 2.87.3
  ASDF_ELIXIR_VERSION=1.20.0-otp-27 just doctor
}

require_clean_main() {
  [[ "$(git branch --show-current)" == 'main' ]] || fail 'the current branch must be main'
  status_output=''
  status_result=0
  status_output=$(git status --porcelain --untracked-files=all) || status_result=$?
  [[ "$status_result" == '0' ]] || fail 'could not inspect the working tree'
  [[ -z "$status_output" ]] || fail 'the working tree must be clean'
}

require_canonical_origin() {
  origin_fetch_urls=''
  origin_fetch_status=0
  origin_fetch_urls=$(git remote get-url --all origin) || origin_fetch_status=$?
  [[ "$origin_fetch_status" == '0' ]] || fail 'could not inspect origin fetch URLs'
  [[ -n "$origin_fetch_urls" && "$origin_fetch_urls" != *$'\n'* ]] ||
    fail 'origin must have exactly one nonempty fetch URL'
  case "$origin_fetch_urls" in
    https://github.com/kokjinsam/itf | https://github.com/kokjinsam/itf.git | git@github.com:kokjinsam/itf.git) ;;
    *) fail "origin fetch URL must be GitHub repository $repository; found $origin_fetch_urls" ;;
  esac

  origin_push_urls=''
  origin_push_status=0
  origin_push_urls=$(git remote get-url --push --all origin) || origin_push_status=$?
  [[ "$origin_push_status" == '0' ]] || fail 'could not inspect origin push URLs'
  [[ -n "$origin_push_urls" && "$origin_push_urls" != *$'\n'* ]] ||
    fail 'origin must have exactly one nonempty push URL'
  case "$origin_push_urls" in
    https://github.com/kokjinsam/itf | https://github.com/kokjinsam/itf.git | git@github.com:kokjinsam/itf.git) ;;
    *) fail "origin push URL must be GitHub repository $repository; found $origin_push_urls" ;;
  esac
  origin_push_url=$origin_push_urls
}

fetch_origin_main() {
  require_canonical_origin
  git fetch origin main
}

fetch_origin_tags() {
  require_canonical_origin
  git fetch origin --tags
}

run_hex_query() {
  expected_output=$1
  expected_line_count=$2
  error_message=$3
  shift 3

  if ! hex_query_stdout_file=$(mktemp "${TMPDIR:-/tmp}/itf-release-hex.XXXXXX"); then
    fail 'could not create temporary storage for Hex query output'
    return 1
  fi
  if ! hex_query_stderr_file=$(mktemp "${TMPDIR:-/tmp}/itf-release-hex.XXXXXX"); then
    rm -f -- "$hex_query_stdout_file" ||
      fail 'could not remove temporary Hex query output'
    fail 'could not create temporary storage for Hex query diagnostics'
    return 1
  fi
  hex_query_status=0
  "$@" >"$hex_query_stdout_file" 2>"$hex_query_stderr_file" || hex_query_status=$?
  hex_query_output_valid=0
  if [[ "$hex_query_status" == '0' && ! -s "$hex_query_stderr_file" &&
    -s "$hex_query_stdout_file" ]] &&
    tail -c 1 "$hex_query_stdout_file" | cmp -s - <(printf '\n') &&
    LC_ALL=C awk -v expected="$expected_output" -v line_count="$expected_line_count" '
      $0 !~ expected { invalid = 1 }
      END { exit(invalid || NR == 0 || (line_count == "one" && NR != 1)) }
    ' "$hex_query_stdout_file"; then
    hex_query_output_valid=1
    hex_query_output=$(<"$hex_query_stdout_file")
  fi
  if ! rm -f -- "$hex_query_stdout_file" "$hex_query_stderr_file"; then
    fail 'could not remove temporary Hex query storage'
    return 1
  fi

  if [[ "$hex_query_output_valid" != '1' ]]; then
    fail "$error_message"
    return 1
  fi
  printf '%s' "$hex_query_output"
}

inspect_hex_package_state() {
  hex_package_output=''
  hex_package_status=0
  hex_package_output=$(mix hex.info "$package" 2>&1) || hex_package_status=$?

  case "$hex_package_status" in
    0)
      hex_packages_output=$(run_hex_query \
        '^[^[:space:]]+ - https://[^[:space:]]+$' \
        many \
        "could not list packages owned by authenticated Hex user $hex_user: query failed or returned malformed output" \
        mix hex.owner packages)
      grep -Fxq "$package - https://hex.pm/packages/$package" <<<"$hex_packages_output" ||
        fail "authenticated Hex user $hex_user does not own $package"
      hex_package_state='existing'
      ;;
    1)
      [[ "$hex_package_output" == "No package with name $package" ]] ||
        fail "could not determine whether the Hex package $package exists"
      hex_package_state='unclaimed'
      ;;
    *)
      fail "could not determine whether the Hex package $package exists"
      ;;
  esac
}

require_artifacts_absent() {
  local_tag_status=0
  git show-ref --verify --quiet "refs/tags/$tag" || local_tag_status=$?
  case "$local_tag_status" in
    0) fail "local tag $tag already exists" ;;
    1) ;;
    *) fail "could not verify that local tag $tag is absent" ;;
  esac

  remote_tag_status=0
  git ls-remote --exit-code --tags origin "refs/tags/$tag" >/dev/null 2>&1 || remote_tag_status=$?
  case "$remote_tag_status" in
    0) fail "remote tag $tag already exists" ;;
    2) ;;
    *) fail "could not verify that remote tag $tag is absent" ;;
  esac

  inspect_hex_package_state
  [[ "$hex_package_state" == "$release_package_state" ]] ||
    fail "Hex package $package changed from $release_package_state to $hex_package_state during release"

  if [[ "$hex_package_state" == 'existing' ]]; then
    hex_release_output=''
    hex_release_status=0
    hex_release_output=$(mix hex.info "$package" "$version" 2>&1) || hex_release_status=$?
    case "$hex_release_status" in
      0) fail "Hex version $package $version already exists" ;;
      1)
        [[ "$hex_release_output" == "No release with name $package $version" ]] ||
          fail "could not verify that Hex version $package $version is absent"
        ;;
      *) fail "could not verify that Hex version $package $version is absent" ;;
    esac
  fi

  github_output=''
  github_status=0
  github_output=$(gh release view "$tag" --repo "$repository" 2>&1) || github_status=$?
  case "$github_status" in
    0) fail "GitHub release $tag already exists" ;;
    1)
      [[ "$github_output" == 'release not found' ]] ||
        fail "could not verify that GitHub release $tag is absent"
      ;;
    *) fail "could not verify that GitHub release $tag is absent" ;;
  esac
}

require_release_sha() {
  require_clean_main
  fetch_origin_main
  head_sha=$(git rev-parse HEAD)
  origin_sha=$(git rev-parse origin/main)
  [[ "$head_sha" == "$release_sha" ]] || fail "HEAD must still equal release SHA $release_sha"
  [[ "$origin_sha" == "$release_sha" ]] || fail "origin/main must still equal release SHA $release_sha"
  require_artifacts_absent
}

require_authentication() {
  current_hex_user=$(run_hex_query \
    '^[[:alnum:]_][[:alnum:]_-]*$' \
    one \
    'Hex authentication query failed or returned malformed output' \
    mix hex.user whoami)
  if [[ -n "${hex_user:-}" ]]; then
    [[ "$current_hex_user" == "$hex_user" ]] ||
      fail "authenticated Hex user changed from $hex_user to $current_hex_user during release"
  fi

  gh auth status --hostname github.com >/dev/null 2>&1 || fail 'GitHub authentication could not be verified'
  github_repository=$(gh repo view "$repository" --json nameWithOwner --jq .nameWithOwner)
  [[ "$github_repository" == "$repository" ]] || fail "GitHub repository must be $repository; found $github_repository"
}

[[ $# -eq 0 ]] || fail 'no arguments are accepted'
[[ -z "${CI+x}" ]] || fail 'CI must not be set'

require_pinned_toolchain

require_clean_main
fetch_origin_main
fetch_origin_tags
release_sha=$(git rev-parse HEAD)
readonly release_sha
origin_sha=$(git rev-parse origin/main)
[[ "$release_sha" == "$origin_sha" ]] || fail 'HEAD must equal origin/main'

version=$(mix eval --no-compile --no-deps-check --no-archives-check 'IO.write(Mix.Project.config()[:version])')
elixir -e '
  version = List.first(System.argv())

  case Version.parse(version) do
    {:ok, parsed} ->
      canonical = "#{parsed.major}.#{parsed.minor}.#{parsed.patch}"

      if parsed.pre != [] or parsed.build != nil or version != canonical do
        System.halt(1)
      end

    :error ->
      System.halt(1)
  end
' "$version" || fail "Mix project version must be stable X.Y.Z; found $version"
tag="v$version"

escaped_version=${version//./\\.}
heading_count=$(grep -Ec "^## $escaped_version - [0-9]{4}-[0-9]{2}-[0-9]{2}$" CHANGELOG.md || true)
[[ "$heading_count" == '1' ]] || fail "CHANGELOG.md must contain exactly one dated heading for $version"
changelog_heading=$(grep -E "^## $escaped_version - [0-9]{4}-[0-9]{2}-[0-9]{2}$" CHANGELOG.md)
changelog_date=${changelog_heading##* - }
elixir -e '
  case Date.from_iso8601(List.first(System.argv())) do
    {:ok, _date} -> :ok
    {:error, _reason} -> System.halt(1)
  end
' "$changelog_date" || fail "CHANGELOG.md date for $version must be a valid calendar date"

release_notes=$(awk -v heading="$changelog_heading" '
  $0 == heading { in_section = 1; next }
  in_section && /^##([[:space:]]|$)/ { exit }
  in_section && /^[[:space:]]*$/ {
    if (has_body) {
      blank_lines = blank_lines $0 ORS
    }
    next
  }
  in_section {
    if (has_body) {
      printf "%s", blank_lines
    }
    print
    has_body = 1
    blank_lines = ""
  }
' CHANGELOG.md)
[[ -n "$release_notes" ]] || fail "the $version changelog section must contain a body"

require_authentication
hex_user=$current_hex_user
readonly hex_user

inspect_hex_package_state
release_package_state=$hex_package_state
readonly release_package_state
require_artifacts_absent

just check
just docs
just package-audit
just consumer-smoke
just test-oracle
just test-apalache
mix hex.publish --dry-run

require_release_sha

printf '\nRelease summary\n'
printf '  Version:    %s\n' "$version"
printf '  Tag:        %s\n' "$tag"
printf '  SHA:        %s\n' "$release_sha"
printf '  Package:    %s (%s)\n' "$package" "$release_package_state"
printf '  Hex user:   %s\n' "$hex_user"
printf '  Repository: %s\n' "$repository"
printf '\nExternal actions\n'
printf '  1. Create annotated local tag %s at %s\n' "$tag" "$release_sha"
printf '  2. Publish %s %s and its documentation to Hex\n' "$package" "$version"
printf '  3. Push only %s to origin\n' "$tag"
printf '  4. Create GitHub release %s from the changelog notes\n' "$tag"
printf '\nType %s to continue: ' "$tag"
IFS= read -r confirmation
[[ "$confirmation" == "$tag" ]] || fail "confirmation did not exactly match $tag"

require_pinned_toolchain
require_authentication
require_release_sha

git tag --annotate --message "Release $tag" "$tag" "$release_sha"
mix hex.publish --yes
git push "$origin_push_url" "refs/tags/$tag:refs/tags/$tag"
gh release create "$tag" \
  --repo "$repository" \
  --verify-tag \
  --title "$tag" \
  --notes "$release_notes"

mix hex.info "$package" "$version" >/dev/null
remote_tag_sha=$(git ls-remote origin "refs/tags/$tag^{}" | awk 'NR == 1 { print $1 }')
[[ "$remote_tag_sha" == "$release_sha" ]] || fail "remote tag $tag does not resolve to $release_sha"
released_tag=$(gh release view "$tag" --repo "$repository" --json tagName --jq .tagName)
[[ "$released_tag" == "$tag" ]] || fail "GitHub release $tag could not be verified"

printf 'release: published %s %s from %s and created %s\n' "$package" "$version" "$release_sha" "$tag"
