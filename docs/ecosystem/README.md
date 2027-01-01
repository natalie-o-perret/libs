# Ecosystem inventory

Choose a task to see what the local API adds, which alternative to consider,
where that alternative fits better, and the source or test for each claim.
[Run the benchmarks](../../benchmarks/README.md) for a measured operation
per component or inspect [the effect of code changes](../../benchmarks/changes.md).
The [earlier ZIP and Go parallel map experiments](measurements.md) use different fixtures.

## Find a library

Each link opens the relevant comparison table. A blank means there is no
dedicated implementation here. A shared row does not imply feature parity.
For example, the Roc FTP package parses commands and replies, while Go
also supplies a client and a server.

| Task | [Blood](blood.md) | [Clojure](clojure.md) | [Gleam](gleam.md) | [Go](go.md) | [Roc](roc.md) |
| --- | --- | --- | --- | --- | --- |
| Structured data | [Data](blood.md#data) | [Data](clojure.md#data) | [Data](gleam.md#gleam-data) | [Data](go.md#data) | [Data](roc.md#data) |
| Identifier masking | [Anonymise](blood.md#dataanonymize) | [Data](clojure.md#data) | [Data](gleam.md#gleam-data) | [Data](go.md#data) | |
| Barcodes | [Barcode](blood.md#databarcode) | [Data](clojure.md#data) | [Data](gleam.md#gleam-data) | [Data](go.md#data) | |
| Images, audio and video | [Media](blood.md#media) | [Data](clojure.md#data) | [Media](gleam.md#gleam-media) | [Data](go.md#data) | [Media](roc.md#media) |
| Archives and compression | [Media](blood.md#media) | [Data](clojure.md#data) | [Media](gleam.md#gleam-media) | [Data](go.md#data) | [Media](roc.md#media) |
| Functional APIs | [Functionalish](blood.md#functionalish) | [Functionalish](clojure.md#functionalish) | | [Functionalish](go.md#functionalish) | |
| SQL | [Typed queries](blood.md#sql) | [JDBC](clojure.md#sql) | [SQLite](gleam.md#gleam-sql) | [Queries](go.md#sql) | |
| OpenAPI | [Router and UI](blood.md#api-docs) | [Ring and UI](clojure.md#api-docs) | | [Router and UI](go.md#api-docs) | [UI](roc.md#api-docs) |
| Terminal UI | [TUI](blood.md#tui) | | | | [TUI](roc.md#tui) |
| Git | [Library](blood.md#git) and [CLI](blood.md#gitcli) | | | | |
| FTP | [Client and server](blood.md#protocolsftp) | [Client and server](clojure.md#protocolsftp) | [Client and test server](gleam.md#gleam-protocolsftp) | [Client and server](go.md#protocolsftp) | [Wire](roc.md#protocolsftp) |
| HTTP helpers | [HTTP](blood.md#protocolshttp) | | | | [HTTP](roc.md#protocolshttp) |
| IRC client, server and bouncer | [IRC](blood.md#protocolsirc) | [IRC](clojure.md#protocolsirc) | [IRC](gleam.md#gleam-protocolsirc) | [IRC](go.md#protocolsirc) | [IRC](roc.md#protocolsirc) |
| Mail | [SMTP and POP3](blood.md#protocolsmail) | | | | [SMTP and POP3](roc.md#protocolsmail) |
| SFTP | [Streams](blood.md#protocolssftp) | [SSH](clojure.md#protocolssftp) | [SSH](gleam.md#gleam-protocolssftp) | [SSH](go.md#protocolssftp) | [Wire](roc.md#protocolssftp) |
| BitTorrent | [Download](blood.md#protocolstorrent) | [Download](clojure.md#protocolstorrent) | [Peer and tracker](gleam.md#gleam-protocolstorrent) | [Download](go.md#protocolstorrent) | [Wire and pieces](roc.md#protocolstorrent) |

## Where the choice matters

| Library | Requirement that favours libs | When to choose something else |
| --- | --- | --- |
| [Blood data](blood.md#data) | Compile a selector once, reuse it on trees with exact numeric tokens and cap the number of matches. | Use gojq for arithmetic and recursive descent if a Go dependency is acceptable. |
| [Clojure SQL](clojure.md#sql) | Roll back on a returned business error and preserve the original return value. | Prefer next.jdbc when you need transaction isolation options. |
| [Gleam SQL](gleam.md#gleam-sql) | A SQLite cursor cannot be reused after its scope ends. A caller can stop early. | Use the underlying Erlang driver for manual statement lifetimes. |
| [Go functionalish](go.md#functionalish) | The measured parallel maps used 58 allocations per operation at the median, compared with over 20,000 in lo/parallel. | For the cheap function, serial seq had the lowest median time. Heavy parallel timings overlapped. |
| [Roc data](roc.md#data) | Compact JSON while retaining duplicate keys and the spelling of a number such as `1.00`. | Use built-in parsing for a known record type. Decoding the local dynamic tree also collapses duplicate keys. |

## How to read the evidence

This survey starts from the [code reviewed on 28 December 2026](https://github.com/natalie-o-perret/libs/tree/9719bff26b738986c2f1bf0fbec618474b4a6254).
The tables group public operations that serve the same purpose. Most commands
appear with their parent library. The Git CLI has its own comparison because
its command-line interface serves a different audience. A client, a daemon and a bouncer have
different alternatives, so each gets its own comparison. Examples, vendored
assets and benchmark runners do not count as separate libraries.

- Start with a library or standard API in the same ecosystem. Some rows
  compare a runtime dependency, another language's tool or a service when it
  solves the same user task. These can require a different deployment model.
  The selection is illustrative. Absence from the survey says nothing about
  whether another implementation exists.
- Follow the upstream link for documented capabilities and the local link for
  implementation details or test assertions. A source comparison can establish
  a difference in API or behaviour. It cannot establish speed, reliability or
  exclusive support. Unversioned upstream pages can change.
- Separate a wrapper's contribution from the dependency's work. For instance,
  FFmpeg decodes the media. The five packages define the same preview formats,
  limits and error cases. [Installation and supported formats](../media.md)
  describe the external tools involved.

Two integration suites exercise the common interfaces. The
[IRC test](../../conformance/irc/devices.py) exercised 125 combinations of
client, bouncer and server, including per-device replay across restarts
([run](https://github.com/natalie-o-perret/libs/actions/runs/52392352689)).
The [media test](../../tools/check_media.py) checked 62 cases per language
on shared fixtures ([run](https://github.com/natalie-o-perret/libs/actions/runs/52390801988)).
Both cover interoperability within this repository. Neither ranks external
implementations.

## Keeping the inventory current

When adding a public capability, update its package table. Name a real
alternative, give a concrete reason to choose each side, and link to local
code or tests. For a numerical claim, include the inputs, versions, command,
raw results and limitations in [measurements](measurements.md).

Run `python3 docs/ecosystem/check.py` from the repository root. CI checks
package coverage, navigation, comparison fields and local evidence offline.
Reviewers check whether every public capability is represented, the
references still support the claims and the comparisons are fair.
