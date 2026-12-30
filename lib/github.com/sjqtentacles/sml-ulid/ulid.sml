(* ulid.sml - ULID encode/decode/compare.

   128 bits total = 48-bit timestamp (top) ++ 80-bit randomness (bottom),
   encoded 5 bits at a time (most significant group first) as 26 Crockford
   Base32 characters. Since 26 * 5 = 130 > 128, the two extra bits are the
   top 2 bits of the very first character, and they are always 0 for any
   value produced by `encode` (timestamp < 2^48 leaves the top 2 of the
   130 bits unused). `decode` therefore rejects any string whose first
   character's value is >= 8, since such a string could never have been
   produced by `encode` and could not round-trip.

   Arithmetic is done on `IntInf.int` (arbitrary precision), not a fixed
   machine word: 130 bits do not fit in any fixed-width word available on
   both compilers, and MLton's default `int` is only 32 bits (see the house
   playbook's MLton-32-bit-int rule), far too narrow for a 48-bit timestamp
   let alone the combined 128/130-bit value. IntInf's `andb`/`orb`/`<<`/`~>>`
   (Standard Basis Library INT_INF signature) are pure bit operations over
   arbitrary-precision integers and behave identically under MLton and
   Poly/ML. *)

structure Ulid :> ULID =
struct
  val alphabet = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

  val two48 : IntInf.int = IntInf.pow (2, 48)
  val mask48 : IntInf.int = two48 - 1
  val mask80 : IntInf.int = IntInf.pow (2, 80) - 1
  val mask5  : IntInf.int = 0x1f

  fun encode { timestampMs : IntInf.int, randomness : Word8Vector.vector } : string =
    let
      val () = if timestampMs < 0 orelse timestampMs >= two48 then raise Domain else ()
      val () = if Word8Vector.length randomness <> 10 then raise Domain else ()

      val randVal : IntInf.int =
        Word8Vector.foldl
          (fn (b, acc) => IntInf.orb (IntInf.<< (acc, 0w8), IntInf.fromInt (Word8.toInt b)))
          0 randomness

      (* 128-bit value: timestamp in the high 48 bits, randomness in the low
         80 bits. *)
      val combined : IntInf.int = IntInf.orb (IntInf.<< (timestampMs, 0w80), randVal)

      fun charAt i =
        let
          val shift = Word.fromInt (5 * (25 - i))
          val v = IntInf.andb (IntInf.~>> (combined, shift), mask5)
        in String.sub (alphabet, IntInf.toInt v) end
    in
      String.implode (List.tabulate (26, charAt))
    end

  (* index of `c` in the canonical alphabet, case-folded; NONE if `c` is not
     one of the 32 canonical characters (this never accepts I, L, O, or U,
     since those are simply absent from `alphabet`). *)
  fun charIndex c =
    let
      val u = Char.toUpper c
      fun scan i =
        if i >= 32 then NONE
        else if String.sub (alphabet, i) = u then SOME i
        else scan (i + 1)
    in scan 0 end

  fun decode (s : string) : { timestampMs : IntInf.int, randomness : Word8Vector.vector } option =
    if String.size s <> 26 then NONE
    else
      let
        val idxs = List.map charIndex (String.explode s)
      in
        if List.exists (fn NONE => true | SOME _ => false) idxs then NONE
        else if valOf (hd idxs) >= 8 then NONE (* would overflow the 48-bit timestamp *)
        else
          let
            val combined : IntInf.int =
              List.foldl
                (fn (SOME v, acc) => IntInf.orb (IntInf.<< (acc, 0w5), IntInf.fromInt v)
                  | (NONE, _) => raise Fail "unreachable: NONE already excluded above")
                0 idxs

            val timestampMs = IntInf.andb (IntInf.~>> (combined, 0w80), mask48)
            val randVal = IntInf.andb (combined, mask80)

            fun byteAt i =
              let val shift = Word.fromInt (8 * (9 - i))
              in Word8.fromInt (IntInf.toInt (IntInf.andb (IntInf.~>> (randVal, shift), 0xff))) end

            val randomness = Word8Vector.tabulate (10, byteAt)
          in
            SOME { timestampMs = timestampMs, randomness = randomness }
          end
      end

  (* `decode` folds case, so the order has to as well: 'a' (value 10) must sort
     before 'B' (value 11). *)
  fun compare (a : string, b : string) : order =
    String.collate (fn (x, y) => Char.compare (Char.toUpper x, Char.toUpper y)) (a, b)
end
