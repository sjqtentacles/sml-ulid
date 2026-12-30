# sml-ulid

[![CI](https://github.com/sjqtentacles/sml-ulid/actions/workflows/ci.yml/badge.svg)](https://github.com/sjqtentacles/sml-ulid/actions/workflows/ci.yml)

[ULID](https://github.com/ulid/spec) (Universally Unique Lexicographically
Sortable Identifier) encode/decode in pure Standard ML.

A ULID is 128 bits: a 48-bit UNIX-epoch millisecond timestamp followed by 80
bits of randomness, canonically encoded as a 26-character string using
Crockford's Base32 alphabet (`0123456789ABCDEFGHJKMNPQRSTVWXYZ` — no I, L,
O, or U). The 10 leftmost characters encode the timestamp and the 16
rightmost encode the randomness, so plain lexicographic string order equals
chronological order.

No dependencies, no FFI, no threads, no clock, no randomness: `encode` takes
the timestamp and the 80 bits of randomness as **explicit parameters**
rather than reading the system clock or an RNG internally, so the same
inputs always produce the same output under both **MLton** and **Poly/ML**.
Callers who want "live" ULIDs compute `timestampMs` from `Time.now ()` and
supply their own 10 bytes of randomness at the call site.

## API

```sml
signature ULID =
sig
  (* Raises Domain if timestampMs < 0 or >= 2^48, or randomness isn't
     exactly 10 bytes. *)
  val encode : {timestampMs : IntInf.int, randomness : Word8Vector.vector} -> string

  (* Total: NONE unless `s` is exactly 26 canonical (case-folded)
     Crockford-Base32 characters representing a round-trippable value. *)
  val decode : string -> {timestampMs : IntInf.int, randomness : Word8Vector.vector} option

  (* Lexicographic string order, ignoring letter case as decode does ==
     chronological order for any strings that decode accepts. *)
  val compare : string * string -> order
end
```

## Quick start

```sml
val bytes = Word8Vector.fromList [0,0x11,0x22,0x33,0x44,0x55,0x66,0x77,0x88,0x99]
val s = Ulid.encode { timestampMs = 1469918176385, randomness = bytes }
(* s = "01ARYZ6S41008J4CT4ANK7F24S" *)

val SOME { timestampMs, randomness } = Ulid.decode s
(* timestampMs = 1469918176385, randomness = bytes *)

val LESS = Ulid.compare (s, Ulid.encode { timestampMs = 1469918176386, randomness = bytes })
```

## Example

Running [`examples/demo.sml`](examples/demo.sml) with `make example` prints:

```
Encoding fixed (timestampMs, randomness) pairs:
  ts=1469918176385, rand=00112233445566778899 -> 01ARYZ6S41008J4CT4ANK7F24S
  ts=1469918176386, rand=00000000000000000000 -> 01ARYZ6S420000000000000000

Decoding them back:
  01ARYZ6S41008J4CT4ANK7F24S -> ts=1469918176385 rand=00112233445566778899
  01ARYZ6S420000000000000000 -> ts=1469918176386 rand=00000000000000000000

compare(): lexicographic order = chronological order:
  compare(a, b) = LESS  (a's timestamp is earlier, so a < b)
  compare(b, a) = GREATER
```

## Build & test

Requires [MLton](http://mlton.org/) and/or [Poly/ML](https://polyml.org/).

```sh
make test        # build + run the suite under MLton
make test-poly   # run the suite under Poly/ML
make all-tests   # both + byte-identical output gate
make example     # build + run the demo
make clean
```

## Installing with smlpkg

```sh
smlpkg add github.com/sjqtentacles/sml-ulid
smlpkg sync
```

Reference `lib/github.com/sjqtentacles/sml-ulid/ulid.mlb` from your own
`.mlb` (MLton / MLKit), or feed `sources.mlb` to `tools/polybuild` (Poly/ML).

## Layout

```
sml.pkg                                       smlpkg manifest
Makefile                                      MLton + Poly/ML targets
.github/workflows/ci.yml                      CI: MLton + Poly/ML
lib/github.com/sjqtentacles/sml-ulid/
  ulid.sig       ULID signature
  ulid.sml       encode/decode/compare implementation
  sources.mlb    ordered source list
  ulid.mlb       public basis
examples/
  demo.sml       fixed (timestamp, randomness) walkthrough
test/
  harness.sml    shared assertion harness
  test.sml       canonical spec vectors + hand-computed vectors (44 checks)
  entry.sml / main.sml
tools/polybuild  Poly/ML build wrapper
```

## Tests

44 deterministic checks: the two worked example strings from the
[ULID spec](https://github.com/ulid/spec) used as a decode/re-encode
round-trip oracle; hand-computed `(timestampMs, randomness) -> string`
vectors derived from the spec's bit-packing algorithm (including the
well-known maximum ULID `7ZZZZZZZZZZZZZZZZZZZZZZZZZ`); encoded-length and
alphabet-membership checks; a round-trip property over several
timestamp/randomness pairs; total-function rejection of malformed input
(wrong length, invalid or excluded characters, timestamp overflow);
case-insensitive decoding; `Domain`-raising on out-of-range `encode`
input; and `compare` giving lexicographic == chronological order,
including same-millisecond tie-breaking by randomness. Run `make all-tests`
to verify identical output under both compilers.

## License

MIT. See [LICENSE](LICENSE).
