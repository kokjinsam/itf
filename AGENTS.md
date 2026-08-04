# Repository CI Provisioning

The root `.tool-versions` is the exact version authority for local development
and CI. Locally, `just setup` installs every declared tool through asdf, and
`just doctor` verifies that asdf-managed environment.

Primary CI may use commit-pinned `erlef/setup-beam` with strict
`.tool-versions` input. The real-Apalache job may additionally use
commit-pinned `actions/setup-java` with `.tool-versions`. The minimum Beam lane
uses explicit compatibility versions instead. CI uses asdf only for just,
Apalache, and Rust, and project workflows invoke public Justfile recipes.
