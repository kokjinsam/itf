--------------------------- MODULE Parameterized ---------------------------
EXTENDS Integers

CONSTANT
  \* @type: Int;
  N

VARIABLE
  \* @type: Int;
  count

Init ==
  count = 0

Next ==
  /\ count < N
  /\ count' = count + 1

TypeOK ==
  /\ N >= 0
  /\ count >= 0
  /\ count <= N

=============================================================================
