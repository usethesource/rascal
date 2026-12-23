module lang::rascal::tests::concrete::Optionals

import ParseTree;

// Tests for matching concrete patterns against optional symbols

lexical A = "a";
lexical B = [b]+;
lexical Sep = "/"+ !>> "/";

lexical O = abs: Sep B? 
          | home: "~" (Sep B)?
          ;

layout W = " "* !>> " ";

syntax S = "x" A? "y" B?;

str optSym((O) `<Sep _>`)          = "none";
str optSym((O) `<Sep _><B b>`)     = "some <b>";
str optSym((O) `~`)                = "home";
str optSym((O) `~<Sep _><B b>`)    = "home <b>";

test bool optAbsent()              = optSym([O] "/") == "none";
test bool optPresent()             = optSym([O] "/bb") == "some bb";
test bool optSeqAbsent()           = optSym([O] "~") == "home";
test bool optSeqPresent()          = optSym([O] "~/b") == "home b";

test bool absentDoesNotMatchPresent()    = (O) `<Sep _>` !:= [O] "/bb";
test bool presentDoesNotMatchAbsent()    = (O) `<Sep _><B _>` !:= [O] "/";
test bool seqAbsentDoesNotMatchPresent() = (O) `~` !:= [O] "~/b";
test bool seqPresentDoesNotMatchAbsent() = (O) `~<Sep _><B _>` !:= [O] "~";

test bool elementHoleBindsElement() = (O) `/<B b>` := [O] "/bb" && B _ := b && "<b>" == "bb";

test bool optHoleMatchesPresent()  = (O) `/<B? b>` := [O] "/bb" && "<b>" == "bb";
test bool optHoleMatchesAbsent()   = (O) `/<B? b>` := [O] "/"   && "<b>" == "";

test bool literalOptMatches()      = (S) `x a y b` := [S] "x a y b";
test bool literalOptDiffers1()     = (S) `x a y b` !:= [S] "x a y bb";
test bool literalOptDiffers2()     = (S) `x a y` !:= [S] "x a y b";
test bool literalOptDiffers3()     = (S) `x y b` !:= [S] "x a y b";
test bool twoOptHoles()            = (S) `x <A a> y <B b>` := [S] "x a y bb" && "<a><b>" == "abb";
test bool secondOptAbsent()        = (S) `x <A a> y` := [S] "x a y" && "<a>" == "a";

str optSwitch(S s) {
    switch(s) {
        case (S) `x y`:             return "neither";
        case (S) `x <A _> y`:       return "A";
        case (S) `x y <B _>`:       return "B";
        case (S) `x <A _> y <B _>`: return "both";
    }
    return "no match";
}

test bool optSwitch1() = [optSwitch([S] x) | x <- ["x y", "x a y", "x y b", "x a y b"]] == ["neither", "A", "B", "both"];
