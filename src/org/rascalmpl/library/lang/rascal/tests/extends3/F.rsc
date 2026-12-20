module lang::rascal::tests::extends3::F

import lang::rascal::tests::extends3::B;
// Original test bool match((B)`a a`) =  true; failed since illegal tree 
// appl(prod(sort("B"),[],{}),[]) was generated as argument
// This is related to issues 1970 abd 3085
// The concrete fragments can only be parsed when layout L1 (from A) propagates via B to this module
test bool match() = (B)`a a` := (B)`a  a`;