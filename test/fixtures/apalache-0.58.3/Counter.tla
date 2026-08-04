---- MODULE Counter ----
EXTENDS Integers

VARIABLE
  \* @type: Int;
  count

Init == count = 0
Next == /\ count < 2 /\ count' = count + 1
Spec == Init /\ [][Next]_count

====
