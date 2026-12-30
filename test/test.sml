(* Tests for sml-ulid.

   Sources:
   - ULID spec: https://github.com/ulid/spec (fetched 2026-07-11). It gives
     two worked example strings:
       ulid()                              -> 01ARZ3NDEKTSV4RRFFQ69G5FAV
       diagram: timestamp "01AN4Z07BY" + randomness "79KA1307SR9X4MV3"
                                            -> 01AN4Z07BY79KA1307SR9X4MV3
     Neither example ships its raw (timestamp, randomness) breakdown, so we
     decode each string with the algorithm below, then re-encode the
     decoded (timestampMs, randomness) pair and check it reproduces the
     exact original string byte-for-byte -- i.e. we use the spec's own
     worked examples as a decode/encode round-trip oracle.
   - All other (timestampMs, randomness) -> string vectors below are
     hand-computed by working through the spec's bit-packing algorithm (a
     48-bit timestamp followed by 80 bits of randomness = 128 bits, encoded
     5 bits at a time as 26 Crockford-Base32 characters, most significant
     first) with a reference Python prototype, then cross-checked against
     the two spec vectors above via the same round-trip property.
   - "7ZZZZZZZZZZZZZZZZZZZZZZZZZ" (timestamp = 2^48-1, all-0xff randomness)
     is also independently well-known as the canonical *maximum* ULID
     string in ULID documentation/discussions. *)

structure Tests =
struct
  open Harness
  structure U = Ulid

  fun hex2 b = String.map Char.toLower (StringCvt.padLeft #"0" 2 (Word8.toString b))
  fun bytesToHex v =
    String.concat (List.map hex2 (Word8Vector.foldr (op ::) [] v))

  fun bytesOf ints = Word8Vector.fromList (List.map Word8.fromInt ints)

  fun runAll () =
    let
      (* -------- decode/encode round trip on the spec's own examples -------- *)
      val () = section "spec worked examples: decode/re-encode round-trips"
      val s1 = "01ARZ3NDEKTSV4RRFFQ69G5FAV"
      val () = check "decode s1 succeeds" (isSome (U.decode s1))
      val () =
        check "s1 timestampMs decodes to a sane positive value"
          (case U.decode s1 of NONE => false | SOME r => #timestampMs r > 0)
      val () =
        checkString "s1 re-encodes to itself"
          (s1, case U.decode s1 of NONE => "<decode failed>" | SOME r => U.encode r)
      val s2 = "01AN4Z07BY79KA1307SR9X4MV3"
      val () =
        checkString "s2 re-encodes to itself"
          (s2, case U.decode s2 of NONE => "<decode failed>" | SOME r => U.encode r)

      (* -------- hand-computed vectors -------- *)
      val () = section "hand-computed encode vectors"
      val () = checkString "ts=0, rand=all-zero"
                 ("00000000000000000000000000",
                  U.encode { timestampMs = 0, randomness = bytesOf (List.tabulate (10, fn _ => 0)) })
      val () = checkString "ts=1, rand=all-zero"
                 ("00000000010000000000000000",
                  U.encode { timestampMs = 1, randomness = bytesOf (List.tabulate (10, fn _ => 0)) })
      val () = checkString "ts=2^48-1 (max), rand=all-0xff (the max ULID)"
                 ("7ZZZZZZZZZZZZZZZZZZZZZZZZZ",
                  U.encode { timestampMs = 281474976710655, randomness = bytesOf (List.tabulate (10, fn _ => 255)) })
      val () = checkString "ts=1469918176385, rand=00 11 22 .. 99"
                 ("01ARYZ6S41008J4CT4ANK7F24S",
                  U.encode { timestampMs = 1469918176385
                           , randomness = bytesOf [0,0x11,0x22,0x33,0x44,0x55,0x66,0x77,0x88,0x99] })
      val () = checkString "ts=1000000000000, rand=all 0x01"
                 ("00X3AAA400040G2081040G2081",
                  U.encode { timestampMs = 1000000000000, randomness = bytesOf (List.tabulate (10, fn _ => 1)) })
      val () = checkString "ts=1, rand=...01 (LSB set)"
                 ("00000000010000000000000001",
                  U.encode { timestampMs = 1, randomness = bytesOf ([0,0,0,0,0,0,0,0,0,1]) })

      (* -------- hand-computed decode vectors (inverse of the above) -------- *)
      val () = section "hand-computed decode vectors"
      val () =
        check "decode max ULID succeeds" (isSome (U.decode "7ZZZZZZZZZZZZZZZZZZZZZZZZZ"))
      val () =
        check "max ULID timestamp = 2^48-1"
          (281474976710655
           = (case U.decode "7ZZZZZZZZZZZZZZZZZZZZZZZZZ" of NONE => ~1 | SOME r => #timestampMs r))
      val () =
        checkString "max ULID randomness = ff*10"
          ("ffffffffffffffffffff",
           case U.decode "7ZZZZZZZZZZZZZZZZZZZZZZZZZ" of
               NONE => "<decode failed>" | SOME r => bytesToHex (#randomness r))
      val () =
        check "zero ULID timestamp = 0"
          (0 = (case U.decode "00000000000000000000000000" of NONE => ~1 | SOME r => #timestampMs r))
      val () =
        checkString "zero ULID randomness = 00*10"
          ("00000000000000000000",
           case U.decode "00000000000000000000000000" of
               NONE => "<decode failed>" | SOME r => bytesToHex (#randomness r))

      (* -------- structural properties -------- *)
      val () = section "structural: length and alphabet"
      val () = check "encoded length is always 26"
                 (String.size (U.encode { timestampMs = 123456789, randomness = bytesOf [1,2,3,4,5,6,7,8,9,10] }) = 26)
      val () =
        check "only canonical Crockford-Base32 characters appear"
          (let
             val s = U.encode { timestampMs = 987654321012
                               , randomness = bytesOf [9,8,7,6,5,4,3,2,1,0] }
             val alphabet = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
           in String.size s = 26
              andalso List.all (fn c => Char.contains alphabet c) (String.explode s)
           end)
      val () = check "no I, L, O, or U ever appear in an encoded ULID"
                 (let
                    val s = U.encode { timestampMs = 999999999999
                                      , randomness = bytesOf (List.tabulate (10, fn i => i * 25)) }
                  in List.all (fn c => not (Char.contains "ILOU" c)) (String.explode s) end)

      (* -------- round trip property -------- *)
      val () = section "round trip: decode (encode x) = SOME x"
      val roundTripCases : (IntInf.int * int list) list =
        [ (0, List.tabulate (10, fn _ => 0))
        , (1, List.tabulate (10, fn _ => 0))
        , (281474976710655, List.tabulate (10, fn _ => 255))
        , (1721000000000, List.tabulate (10, fn i => i))
        , (42, [255,0,255,0,255,0,255,0,255,0])
        ]
      val () =
        check "all round-trip cases hold"
          (List.all
             (fn (tsI, rand) =>
                let
                  val rv = bytesOf rand
                  val encoded = U.encode { timestampMs = tsI, randomness = rv }
                in
                  case U.decode encoded of
                      NONE => false
                    | SOME { timestampMs, randomness } =>
                        timestampMs = tsI andalso randomness = rv
                end)
             roundTripCases)

      (* -------- decode: total, rejects malformed input -------- *)
      val () = section "decode: rejects malformed input (total function)"
      val () = check "wrong length (25 chars) -> NONE"
                 (U.decode "0000000000000000000000000" = NONE)
      val () = check "wrong length (27 chars) -> NONE"
                 (U.decode "000000000000000000000000000" = NONE)
      val () = check "empty string -> NONE" (U.decode "" = NONE)
      val () = check "invalid character '!' -> NONE"
                 (U.decode "0000000000000000000000000!" = NONE)
      val () = check "letter I (excluded from alphabet) -> NONE"
                 (U.decode "0000000000000000000000000I" = NONE)
      val () = check "letter L (excluded from alphabet) -> NONE"
                 (U.decode "0000000000000000000000000L" = NONE)
      val () = check "letter O (excluded from alphabet) -> NONE"
                 (U.decode "0000000000000000000000000O" = NONE)
      val () = check "letter U (excluded from alphabet) -> NONE"
                 (U.decode "0000000000000000000000000U" = NONE)
      val () = check "first char too large (would overflow 48-bit timestamp) -> NONE"
                 (U.decode "80000000000000000000000000" = NONE)
      val () = check "first char '7' (max valid) -> SOME"
                 (isSome (U.decode "7ZZZZZZZZZZZZZZZZZZZZZZZZZ"))

      (* -------- decode: case-insensitive per spec -------- *)
      val () = section "decode: case-insensitive"
      val () =
        check "lowercase decodes the same as uppercase"
          (U.decode "01arz3ndektsv4rrffq69g5fav" = U.decode "01ARZ3NDEKTSV4RRFFQ69G5FAV")

      (* -------- encode: precondition violations raise -------- *)
      val () = section "encode: raises on out-of-range input"
      val () = checkRaises "negative timestamp raises"
                 (fn () => U.encode { timestampMs = ~1, randomness = bytesOf (List.tabulate (10, fn _ => 0)) })
      val () = checkRaises "timestamp >= 2^48 raises"
                 (fn () => U.encode { timestampMs = 281474976710656, randomness = bytesOf (List.tabulate (10, fn _ => 0)) })
      val () = checkRaises "randomness shorter than 10 bytes raises"
                 (fn () => U.encode { timestampMs = 0, randomness = bytesOf [1,2,3] })
      val () = checkRaises "randomness longer than 10 bytes raises"
                 (fn () => U.encode { timestampMs = 0, randomness = bytesOf (List.tabulate (11, fn i => i)) })

      (* -------- compare: lexicographic = chronological -------- *)
      val () = section "compare: lexicographic order = chronological order"
      val early = U.encode { timestampMs = 1000, randomness = bytesOf (List.tabulate (10, fn _ => 0)) }
      val late  = U.encode { timestampMs = 2000, randomness = bytesOf (List.tabulate (10, fn _ => 0)) }
      val () = check "earlier timestamp compares LESS than later timestamp"
                 (U.compare (early, late) = LESS)
      val () = check "later timestamp compares GREATER than earlier"
                 (U.compare (late, early) = GREATER)
      val () = check "identical strings compare EQUAL"
                 (U.compare (early, early) = EQUAL)
      val sameTsLowRand  = U.encode { timestampMs = 5000, randomness = bytesOf (List.tabulate (10, fn _ => 0)) }
      val sameTsHighRand = U.encode { timestampMs = 5000, randomness = bytesOf ([255] @ List.tabulate (9, fn _ => 0)) }
      val () = check "same millisecond: greater randomness compares GREATER"
                 (U.compare (sameTsLowRand, sameTsHighRand) = LESS)
      val () =
        check "monotonic sequence of increasing timestamps compares strictly increasing pairwise"
          (let
             val ts : IntInf.int list = [0, 1000, 999999999999, 281474976710655]
             val strs = List.map (fn t => U.encode { timestampMs = t
                                                     , randomness = bytesOf (List.tabulate (10, fn _ => 0)) })
                                  ts
             fun adjacentIncreasing [] = true
               | adjacentIncreasing [_] = true
               | adjacentIncreasing (a :: b :: rest) =
                   U.compare (a, b) = LESS andalso adjacentIncreasing (b :: rest)
           in adjacentIncreasing strs end)
      (* decode folds case, so compare must too: A = 10 and B = 11 *)
      val () = check "lower case a (ts 10) before upper case B (ts 11)"
                 (U.compare ("000000000a0000000000000000", "000000000B0000000000000000") = LESS)
      val () = check "upper case A (ts 10) before lower case b (ts 11)"
                 (U.compare ("000000000A0000000000000000", "000000000b0000000000000000") = LESS)
      val () = check "upper case B (ts 11) after lower case a (ts 10)"
                 (U.compare ("000000000B0000000000000000", "000000000a0000000000000000") = GREATER)
      val () = check "same value in different case compares EQUAL"
                 (U.compare ("01arz3ndektsv4rrffq69g5fav", "01ARZ3NDEKTSV4RRFFQ69G5FAV") = EQUAL)
      val () = check "digits before lower case letters"
                 (U.compare ("00000000090000000000000000", "000000000a0000000000000000") = LESS)
    in
      Harness.run ()
    end

  val run = runAll
end
