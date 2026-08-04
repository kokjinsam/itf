# itf-rs test oracle

This test-only CLI pins `itf` 0.4.0 and emits a canonical JSON view used to
compare the shared Elixir/Rust decoding subset. The canonical form retains the
ITF tags `#bigint`, `#tup`, `#set`, `#map`, and `#unserializable`. Booleans,
numbers, and strings remain native JSON primitives, sequences remain arrays,
and records remain JSON objects. Set elements and map entries are sorted by
their canonical JSON rendering so unordered containers compare
deterministically; record keys use deterministic JSON-object ordering.

The shared comparison fixture deliberately excludes variants, raw numbers,
and metadata that the Elixir and Rust implementations do not preserve
equivalently.

It is development evidence, not runtime code, and is excluded from the Hex
package.
