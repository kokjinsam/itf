#!/bin/sh
set -eu

repository=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
smoke_root=$(mktemp -d "${TMPDIR:-/tmp}/itf-consumer.XXXXXX")
package="$smoke_root/package"
consumer="$smoke_root/consumer"

cd "$repository"
mix hex.build --unpack --output "$package"
mkdir "$consumer"
cp test/support/consumer/mix.exs "$consumer/mix.exs"
cp -R test/support/consumer/test "$consumer/test"

cd "$consumer"
ITF_PACKAGE_PATH="$package" mix deps.get
ITF_PACKAGE_PATH="$package" mix compile --warnings-as-errors
ITF_PACKAGE_PATH="$package" mix test

printf 'clean unpacked-package consumer smoke passed: %s\n' "$consumer"
