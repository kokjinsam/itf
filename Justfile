default: help

help:
    @just --list

setup:
    #!/usr/bin/env bash
    set -euo pipefail
    fail() { printf 'setup: %s\n' "$*" >&2; exit 1; }
    command -v asdf >/dev/null || fail "asdf 0.16.5 is required"
    [[ "$(asdf --version)" == "asdf version 0.16.5" ]] || fail "asdf 0.16.5 is required; found $(asdf --version)"

    plugins=(
      "erlang|https://github.com/asdf-vm/asdf-erlang.git"
      "elixir|https://github.com/asdf-vm/asdf-elixir.git"
      "java|https://github.com/halcyon/asdf-java.git"
      "rust|https://github.com/code-lever/asdf-rust.git"
      "just|https://github.com/olofvndrhr/asdf-just.git"
      "apalache|https://github.com/kokjinsam/asdf-apalache.git"
      "github-cli|https://github.com/bartlomiejdanek/asdf-github-cli.git"
    )

    for entry in "${plugins[@]}"; do
      name="${entry%%|*}"
      expected_url="${entry#*|}"
      actual_url="$(asdf plugin list --urls | awk -v name="$name" '$1 == name { print $2 }')"
      if [[ -n "$actual_url" ]]; then
        [[ "$actual_url" == "$expected_url" ]] || fail "$name plugin URL mismatch: expected $expected_url, found ${actual_url:-unknown}"
      else
        asdf plugin add "$name" "$expected_url"
      fi
    done

    asdf install

doctor:
    #!/usr/bin/env bash
    set -euo pipefail
    fail() { printf 'doctor: %s\n' "$*" >&2; exit 1; }
    command -v asdf >/dev/null || fail "asdf 0.16.5 is required"
    [[ "$(asdf --version)" == "asdf version 0.16.5" ]] || fail "asdf 0.16.5 is required; found $(asdf --version)"

    selected() {
      asdf current "$1" | awk -v name="$1" '$1 == name { print $2; exit }'
    }
    require_selection() {
      local tool="$1" expected="$2" actual
      actual="$(selected "$tool")"
      [[ "$actual" == "$expected" ]] || fail "$tool selection: expected $expected, found ${actual:-none}"
    }
    require_path() {
      local tool="$1" executable="$2" root path
      root="$(asdf where "$tool")"
      path="$(asdf which "$executable")"
      case "$path" in
        "$root"/*) ;;
        *) fail "$executable path $path is outside $root" ;;
      esac
    }

    expected_elixir="${ASDF_ELIXIR_VERSION:-1.20.0-otp-27}"
    case "$expected_elixir" in
      1.20.0-otp-27|1.18.4-otp-27) ;;
      *) fail "unsupported Elixir selection $expected_elixir" ;;
    esac

    require_selection erlang 27.0
    require_selection elixir "$expected_elixir"
    require_selection java temurin-17.0.20+8
    require_selection rust 1.85.0
    require_selection just 1.54.0
    require_selection apalache 0.58.3
    require_selection github-cli 2.87.3

    require_path erlang erl
    require_path elixir elixir
    require_path java java
    require_path rust rustc
    require_path rust cargo
    require_path just just
    require_path apalache apalache-mc
    require_path github-cli gh

    otp_release="$(asdf exec erl -noshell -eval 'io:format("~s", [erlang:system_info(otp_release)]), halt().')"
    [[ "$otp_release" == "27" ]] || fail "Erlang OTP release: expected 27, found $otp_release"

    elixir_output="$(asdf exec elixir --version)"
    expected_elixir_version="${expected_elixir%%-otp-*}"
    grep -Fq "Elixir $expected_elixir_version" <<<"$elixir_output" || fail "unexpected Elixir version output"
    grep -Fq "compiled with Erlang/OTP 27" <<<"$elixir_output" || fail "Elixir was not compiled for OTP 27"

    java_output="$(asdf exec java -XshowSettings:properties -version 2>&1)"
    grep -Fq "17.0.20+8" <<<"$java_output" || fail "unexpected Java build"
    grep -Fq "java.vendor = Eclipse Adoptium" <<<"$java_output" || fail "Java vendor is not Eclipse Adoptium"

    [[ "$(asdf exec rustc --version)" == rustc\ 1.85.0\ * ]] || fail "unexpected rustc version"
    [[ "$(asdf exec cargo --version)" == cargo\ 1.85.0\ * ]] || fail "unexpected cargo version"
    [[ "$(asdf exec just --version)" == "just 1.54.0" ]] || fail "unexpected just version"
    [[ "$(asdf exec apalache-mc version)" == "0.58.3" ]] || fail "unexpected Apalache version"
    [[ "$(asdf exec gh --version | awk 'NR == 1 { print $3 }')" == "2.87.3" ]] || fail "unexpected GitHub CLI version"

deps:
    mix local.hex 2.4.2 --force
    mix deps.get

test-minimum:
    #!/usr/bin/env bash
    set -euo pipefail
    elixir_output="$(elixir --version)"
    grep -Fq "Erlang/OTP 27" <<<"$elixir_output" || { printf 'test-minimum requires Erlang/OTP 27\n' >&2; exit 1; }
    grep -Fq "Elixir 1.18.4" <<<"$elixir_output" || { printf 'test-minimum requires Elixir 1.18.4\n' >&2; exit 1; }
    mix compile --warnings-as-errors
    mix test

check:
    mix check

docs:
    mix docs --warnings-as-errors

package-audit:
    scripts/audit_package.sh

consumer-smoke:
    scripts/consumer_smoke.sh

test-oracle:
    mix test --include oracle test/oracle_test.exs

test-apalache:
    #!/usr/bin/env bash
    set -euo pipefail
    java_home="${JAVA_HOME:-}"
    if [[ -z "$java_home" ]]; then
      java_home="$(asdf where java)"
    fi
    JAVA_HOME="$java_home" PATH="$java_home/bin:$PATH" mix test --include apalache test/apalache/real_apalache_test.exs

release:
    scripts/release.sh
