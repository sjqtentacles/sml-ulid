(* demo.sml - encode a couple of fixed (timestamp, randomness) pairs, print
   the ULID strings, decode them back, and show compare() giving
   lexicographic = chronological order. Deterministic: identical output on
   every run and both compilers (no wall clock, no RNG -- timestamps and
   randomness are fixed inputs, per the library's purity contract). *)

structure U = Ulid

fun bytesOf ints = Word8Vector.fromList (List.map Word8.fromInt ints)
fun hex2 b = String.map Char.toLower (StringCvt.padLeft #"0" 2 (Word8.toString b))
fun bytesToHex v = String.concat (List.map hex2 (Word8Vector.foldr (op ::) [] v))

val () = print "Encoding fixed (timestampMs, randomness) pairs:\n"

val a = { timestampMs = 1469918176385 : IntInf.int
        , randomness = bytesOf [0,0x11,0x22,0x33,0x44,0x55,0x66,0x77,0x88,0x99] }
val aStr = U.encode a
val () = print ("  ts=1469918176385, rand=00112233445566778899 -> " ^ aStr ^ "\n")

val b = { timestampMs = 1469918176386 : IntInf.int
        , randomness = bytesOf [0,0,0,0,0,0,0,0,0,0] }
val bStr = U.encode b
val () = print ("  ts=1469918176386, rand=00000000000000000000 -> " ^ bStr ^ "\n")

val () = print "\nDecoding them back:\n"
val () =
  List.app
    (fn s =>
       case U.decode s of
           NONE => print ("  " ^ s ^ " -> decode failed\n")
         | SOME { timestampMs, randomness } =>
             print ("  " ^ s ^ " -> ts=" ^ IntInf.toString timestampMs
                    ^ " rand=" ^ bytesToHex randomness ^ "\n"))
    [aStr, bStr]

val () = print "\ncompare(): lexicographic order = chronological order:\n"
val () = print ("  compare(a, b) = "
                ^ (case U.compare (aStr, bStr) of
                       LESS => "LESS" | EQUAL => "EQUAL" | GREATER => "GREATER")
                ^ "  (a's timestamp is earlier, so a < b)\n")
val () = print ("  compare(b, a) = "
                ^ (case U.compare (bStr, aStr) of
                       LESS => "LESS" | EQUAL => "EQUAL" | GREATER => "GREATER")
                ^ "\n")
