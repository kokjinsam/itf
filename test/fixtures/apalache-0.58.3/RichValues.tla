---- MODULE RichValues ----

VARIABLES
  \* @type: Seq(Int);
  sequence,
  \* @type: <<Int, Str>>;
  tuple,
  \* @type: Set(Int);
  setValue,
  \* @type: Int -> Str;
  mapValue,
  \* @type: [a: Int, b: Str];
  record,
  \* @type: Seq(Set(Int));
  nested,
  \* @type: Int;
  big

Vars == <<sequence, tuple, setValue, mapValue, record, nested, big>>

Init ==
  /\ sequence = <<1, 2>>
  /\ tuple = <<3, "three">>
  /\ setValue = {4, 5}
  /\ mapValue = [key \in {6, 7} |-> IF key = 6 THEN "six" ELSE "seven"]
  /\ record = [a |-> 8, b |-> "eight"]
  /\ nested = <<{9, 10}>>
  /\ big = 123456789012345678901234567890

Next == UNCHANGED Vars
Spec == Init /\ [][Next]_Vars

====
