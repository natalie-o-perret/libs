# Blood comparison notes

Use the IDs in [all measurements](cases.md). The [Blood driver](../../benchmarks/blood/main.blood)
times compiled library calls, while the [Python side](../../benchmarks/blood_ref.py)
implements the checked operation with the named dependency.

- **13, identifier masking.** [Hex identifiers](../../blood/data/anonymize/identifiers.blood)
  now request entropy once per identifier. The low nibble selects one of
  16 symbols, preserving letter case. A short read fails before indexing.
  The fixture checks that a single value changes. The library also maintains
  a mapping for repeated identifiers in a tree.
- **14, QR.** Both implementations use ZXing. The [native reader](../../blood/data/barcode/barcode.c)
  first asks for one symbol. If that symbol cannot be used, a second scan
  uses the original symbol limit. An empty scan proceeds to the pure-image
  fallback. This measures a generated upright QR code. Mixed-symbol images
  and unsuccessful scans can take additional passes.
- **16 to 20, CLI.** The [startup table](startup.md) separates launching Blood
  from the complete operation. A single libav process can now decode the
  media fixtures. ZIP and gzip still start a separate archive reader that
  validates every header and buffers output until validation succeeds.
- **22 and 23, SQL.** The [typed query](../../blood/sql/query.blood)
  receives a materialised result from the database layer, maps its labelled
  column and decodes the first record. The reference reads tuple element
  zero from a SQLite cursor. Both use a live in-memory database. Case 23
  includes transaction management. Compare case 21 to see binding in isolation.
  A backend cursor would allow early exit on larger results. These queries
  return only one row, so early exit alone cannot explain this gap.
- **46 and 47, FTP.** The same Python client logs in to each loopback server
  in [listener tests](../../benchmarks/listeners.py). Case 46 negotiates
  verified TLS 1.3, while 47 sends a plain NOOP. They have different command
  sequences. Their difference cannot be treated as pure TLS time. Compare
  the paired order and range columns for 47 in [variation](variation.md).
  The full handshake remains in the timed path.
- **63, history.** The [parser](../../blood/protocols/irc/message.blood)
  stores the command separately and transfers the parameter vector directly.
  The driver still creates 32 timestamped entries with cloned messages.
  Python repeats references to a single tokenised message. Both select the
  latest five, so this workload includes building the history.
