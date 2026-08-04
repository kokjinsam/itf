# Fixture provenance

The directories intentionally distinguish provider evidence from examples
derived from the ITF format description.

## `apalache-0.58.3/`

`counter.itf.json` is real output from Apalache 0.58.3 (`build: f4ac7ff`),
generated on 2026-08-01 from `Counter.tla` and `Counter.cfg` with:

```console
apalache-mc --out-dir=.fixture-generation simulate \
  --config=test/fixtures/apalache-0.58.3/Counter.cfg \
  --length=3 --max-run=1 --output-traces \
  test/fixtures/apalache-0.58.3/Counter.tla
```

The simulator returned 12 after materializing the trace because the bounded
counter reaches a deadlock. The fixture SHA-256 is
`355f229b20225d5a8ba3097a76d61018e49167c097b3acc9ec52ae96cb334412`.
It covers metadata, state metadata, variables, finite states, and big integers.

`rich-values.itf.json` is real output generated from `RichValues.tla` and
`RichValues.cfg` with the same command shape, `--features=no-rows`, and
`--length=1`. Its SHA-256 is
`198dfa359e61b75f832a5f85d13a9a8050c3f41edb59560144c1df578b585fff`.
It covers sequences, tuples, sets, maps/functions, records, nested values, and
an arbitrary-size integer. The feature flag selects Apalache's legacy precise
record annotation syntax used by the source.

`parameterized.itf.json` is real output from Apalache 0.58.3
(`build: f4ac7ff`), generated on 2026-08-01 from `Parameterized.tla` and
`Parameterized.cfg` with:

```console
asdf exec apalache-mc --out-dir=<owned temp> simulate \
  --config=test/fixtures/apalache-0.58.3/Parameterized.cfg \
  --length=1 --max-run=1 --output-traces \
  test/fixtures/apalache-0.58.3/Parameterized.tla
```

The simulator returned 0 and produced exactly one numbered trace. Apalache
also wrote its byte-identical unnumbered `example.itf.json` alias; the fixture
preserves the numbered `example1.itf.json` bytes. The fixture SHA-256 is
`c19130ba9017e459ee453e475ffe76148bf28b5a68ce599965adbe1bcdbbeebf`.
It covers the `N` parameter declaration, Apalache's repetition of `N = 2` in
every state, the `count` variable declaration, and the `count` progression
from 0 to 1.

## `format-derived/`

These files are not claimed as Apalache output:

- `shared-values.itf.json` is derived from ADR-015 and covers parameters,
  lasso indexing and unserializable values alongside the shared value forms.
  It is also the
  documented shared-subset input for the `itf-rs` oracle.
- `variant.itf.json` is derived from ADR-015 because `itf-rs` 0.4.0 has no
  variant representation. It covers the exact `tag`/`value` form.
