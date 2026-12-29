(* ulid.sig

   ULID: Universally Unique Lexicographically Sortable Identifier.
   Spec: https://github.com/ulid/spec

   A ULID is 128 bits: a 48-bit UNIX-epoch millisecond timestamp followed by
   80 bits of randomness, canonically encoded as a 26-character string using
   Crockford's Base32 alphabet (`0123456789ABCDEFGHJKMNPQRSTVWXYZ` -- no I,
   L, O, or U, to avoid visual ambiguity). The 10 leftmost characters encode
   the timestamp, the 16 rightmost encode the randomness; lexicographic
   string order therefore equals chronological order (ties within the same
   millisecond are broken by whatever randomness was supplied).

   Pure and deterministic (house rule): this library never reads the wall
   clock and never draws from an internal RNG. `encode` takes the timestamp
   and the 80 bits of randomness as EXPLICIT parameters, so the same inputs
   always produce the same output on every call and under every compiler.
   Callers who want a "live" ULID compute `timestampMs` from `Time.now ()`
   (converted to milliseconds since the epoch) and supply their own 10 bytes
   of randomness at the call site -- this library does not, and cannot,
   generate either for you.

   Decoding only recognizes the canonical alphabet (case-insensitively: the
   spec calls the encoding case-insensitive, and letters are folded via
   `Char.toUpper` before lookup; the excluded letters I, L, O, U are never
   accepted, i.e. this library does NOT do Crockford's optional I/L/O/U ->
   1/1/0/(rejected) reader substitution). A first character whose value
   would require more than 48 significant timestamp bits is rejected, since
   it could not have been produced by `encode` and could not round-trip. *)

signature ULID =
sig
  (* encode {timestampMs, randomness}: canonical 26-char ULID string.
     Raises Domain if timestampMs is negative or >= 2^48, or if
     `randomness` is not exactly 10 bytes (Word8Vector.length <> 10). *)
  val encode : {timestampMs : IntInf.int, randomness : Word8Vector.vector} -> string

  (* decode s: total. NONE unless `s` is exactly 26 characters drawn from
     the canonical (case-folded) Crockford Base32 alphabet and represents a
     valid (round-trippable) 48-bit-timestamp + 80-bit-randomness pair. *)
  val decode : string -> {timestampMs : IntInf.int, randomness : Word8Vector.vector} option

  (* lexicographic string order, ignoring letter case as `decode` does; for
     any two strings that `decode` accepts this is exactly chronological order
     (per the spec), and EQUAL means they decode to the same value. *)
  val compare : string * string -> order
end
