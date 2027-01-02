module lang::rascal::tests::concrete::Regulars

import IO;

syntax A = "a";
syntax B = "b";

syntax AStarList = A*;
syntax BPlusList = B+;

syntax ASepStarList = {A ","}*;
syntax BSepPlusList = {B ","}*;

syntax AOpt = A?;

syntax ABC = "a" | "b" | "c";
syntax ABCStarList = ABC*;
syntax ABCPlusList = ABC+;
syntax ABCSepStarList = {ABC ","}*;
syntax ABCBlock = "[" ABC* "]";

syntax Empty = () ();

syntax AAltB = (A | B);

syntax ASeqB = (A B);

lexical Name = [a-z]+;

import ParseTree;

// null hypothesis, normal non-terminals still work
test bool normalSort()
    = A _ := (A) `a`;

test bool normalLex()
    = Name _ := (Name) `daffyduck`;

// star list

test bool starListEmpty() 
    = A* _ := (A*) ``;

test bool starListSingle() 
    = A* _ := (A*) `a`;

test bool starListMany() 
    = A* _ := (A*) `aa`;

test bool starListCompanionSingle() 
    = A+ _ := (A+) `a`;

test bool starListCompanionMany() 
    = A+ _ := (A+) `aa`;

test bool starListWithElementHole()
    = (A*) `a<A _>a` := (A*) `aaa`;

test bool starListWithSubListHoleEmpty()
    = (A*) `a<A* _>a` := (A*) `aa`;

test bool starListWithSubListHoleNonEmpty()
    = (A*) `a<A+ _>a` := (A*) `aaa`;

test bool starListWithSubListHoleMany()
    = (A*) `a<A* _>a` := (A*) `aaaaa`;

test bool starListWithSubListHoleFirst()
    = (A*) `<A* _>a` := (A*) `a` && (A*) `<A* _>a` := (A*) `aaa`;

test bool starListWithSubListHoleLast()
    = (A*) `a<A* _>` := (A*) `a` && (A*) `a<A* _>` := (A*) `aaa`;

test bool starListWithSubListHoleTooShort()
    = (A*) `aa<A* _>aa` !:= (A*) `aaa`;

test bool starListWithPlusHoleIsNotEmpty()
    = (A*) `a<A+ _>a` !:= (A*) `aa`;

test bool starListWithPlusHoleBinds()
    = (A*) `a<A+ x>a` := (A*) `aaaa` && "<x>" == "aa";

test bool plusListWithStarHoleEmpty()
    = (A+) `a<A* _>a` := (A+) `aa`;

test bool sepListWithSubListHoleEmpty()
    = ({A ","}*) `a,<{A ","}* _>,a` := ({A ","}*) `a,a`;

test bool sepListWithSubListHoleMany()
    = ({A ","}*) `a,<{A ","}* _>,a` := ({A ","}*) `a,a,a,a`;

// plus list 

test bool plusListSingle() 
    = A+ _ := (A+) `a`;

test bool plusListMany() 
    = A+ _ := (A+) `aa`;

test bool plusListCompanionEmpty() 
    = A* _ := (A*) ``;

test bool plusListCompanionSingle() 
    = A+ _ := (A*) `a`;

test bool plusListCompanionMany() 
    = A+ _ := (A*) `aa`;

// lists with several list holes, these require backtracking

test bool twoStarHoles()
    = (ABC*) `<ABC* x>a<ABC* y>` := (ABC*) `bbab` && "<x>" == "bb" && "<y>" == "b";

test bool twoStarHolesAnonymous()
    = (ABC*) `<ABC* _>a<ABC* _>` := (ABC*) `bbab`;

test bool twoStarHolesNoMatch()
    = (ABC*) `<ABC* _>a<ABC* _>` !:= (ABC*) `bbb`;

test bool twoPlusHoles()
    = (ABC*) `<ABC+ _>a<ABC+ _>` := (ABC*) `aab`;

test bool twoPlusHolesNoMatch()
    = (ABC*) `<ABC+ _>a<ABC+ _>` !:= (ABC*) `abb`;

test bool twoStarHolesTwoElements()
    = (ABC*) `<ABC* x>ab<ABC* y>` := (ABC*) `aabb` && "<x>" == "a" && "<y>" == "b";

test bool twoStarHolesTwoElementsNoMatch()
    = (ABC*) `<ABC* _>ab<ABC* _>` !:= (ABC*) `aacb`;

test bool threeStarHoles()
    = (ABC*) `<ABC* x>a<ABC* y>b<ABC* z>` := (ABC*) `cacbc` && "<x>" == "c" && "<y>" == "c" && "<z>" == "c";

test bool twoSepStarHoles()
    = ({ABC ","}*) `<{ABC ","}* x>,a,<{ABC ","}* y>` := ({ABC ","}*) `b,b,a,b` && "<x>" == "b,b" && "<y>" == "b";

test bool twoSepStarHolesNoMatch()
    = ({ABC ","}*) `<{ABC ","}* _>,a,<{ABC ","}* _>` !:= ({ABC ","}*) `b,b`;

test bool twoStarHolesAllSolutions()
    = ["<e>" | (ABC*) `<ABC* _><ABC e><ABC* _>` := (ABC*) `abc`] == ["a", "b", "c"];

int abcInSwitch(ABC* l) {
    switch(l) {
        case (ABC*) `<ABC* _>ab<ABC* _>`: return 1;
        case (ABC*) `<ABC* _>b<ABC* _>`: return 2;
        default: return 3;
    }
}

test bool twoStarHolesInSwitch()
    = abcInSwitch((ABC*) `cabc`) == 1 && abcInSwitch((ABC*) `cbac`) == 2 && abcInSwitch((ABC*) `cac`) == 3;

int abcBlockInSwitch(ABCBlock b) {
    switch(b) {
        case (ABCBlock) `[<ABC* _>a<ABC* _>b]`: return 1;
        case (ABCBlock) `[<ABC* _>b<ABC* _>]`: return 2;
        default: return 3;
    }
}

test bool twoNestedStarHolesInSwitch()
    = abcBlockInSwitch((ABCBlock) `[cacb]`) == 1 && abcBlockInSwitch((ABCBlock) `[cbc]`) == 2 && abcBlockInSwitch((ABCBlock) `[a]`) == 3;

// list holes with a variable that already has a value only match an equal list

@ignoreInterpreter{Interpreter always introduces a new variable for a list hole}
test bool repeatedStarHole()
    = (ABC*) `<ABC* x>a<ABC* x>` := (ABC*) `cbacb` && "<x>" == "cb";

@ignoreInterpreter{Interpreter always introduces a new variable for a list hole}
test bool repeatedStarHoleNoMatch()
    = (ABC*) `<ABC* x>a<ABC* x>` !:= (ABC*) `bac`;

@ignoreInterpreter{Interpreter always introduces a new variable for a list hole}
test bool repeatedStarHoleBacktracking()
    = (ABC*) `<ABC* x>a<ABC* x>` := (ABC*) `abaaaba` && "<x>" == "aba";

@ignoreInterpreter{Interpreter always introduces a new variable for a list hole}
test bool repeatedStarHoleAllSolutions()
    = ["<x>" | (ABC*) `<ABC* x><ABC* x><ABC* _>` := (ABC*) `aaaa`] == ["", "a", "aa"];

@ignoreInterpreter{Interpreter always introduces a new variable for a list hole}
test bool repeatedSepStarHole()
    = ({ABC ","}*) `<{ABC ","}* x>,a,<{ABC ","}* x>` := ({ABC ","}*) `b,c,a,b,c` && "<x>" == "b,c";

@ignoreInterpreter{Interpreter always introduces a new variable for a list hole}
test bool boundStarHole() {
    ABC* z = (ABC*) `b`;
    return (ABC*) `<ABC* _>a<ABC* z>c<ABC* _>` := (ABC*) `accabcb`;
}

@ignoreInterpreter{Interpreter always introduces a new variable for a list hole}
test bool boundStarHoleNoMatch() {
    ABC* z = (ABC*) `c`;
    return (ABC*) `<ABC* z>a<ABC* _>` !:= (ABC*) `bab`;
}

@ignoreInterpreter{Interpreter always introduces a new variable for a list hole}
test bool unsetSepStarHole() {
    {ABC ","}* z;
    return ({ABC ","}*) `<{ABC ","}* _>,a,<{ABC ","}* z>,b` := ({ABC ","}*) `a,a,c,b` && "<z>" == "a,c";
}

// opt

test bool optAbsent()
    = (A?) _ := (A?) ``;

test bool optPresent()
    = (A?) _ := (A?) `a`;

test bool optHole()
    = (A?) `<A _>` := (A?) `a`;

// empty

test bool empty()
    = (()) _ := (()) ``;

// alt
test bool altA() 
    = (A|B) _ := ((A|B)) `a`;

test bool altB() 
    = (A|B) _ := ((A|B)) `b`;

test bool altHoleA()
    = ((A|B)) `<A _>` := ((A|B)) `a`;

test bool altHoleB()
    = ((A|B)) `<B _>` := ((A|B)) `b`;

// seq

// test bool seqAB() 
//     = (A B) _ := ((A B)) `ab`;

// test bool seqHoleAB()
//     = ((A B)) `<A _><B _>` := ((A B)) `ab`;


// Conditions with list holes in string templates: precisely one branch contributes, and only once

str ifElseTemplate(ABC* t) = "<if((ABC*) `a<ABC* _>` := t){>yes<}else{>no<}>";

test bool wildcardStarHoleInIfElseTemplate1() = ifElseTemplate((ABC*) `abc`) == "yes";
test bool wildcardStarHoleInIfElseTemplate2() = ifElseTemplate((ABC*) `bc`) == "no";

str ifTemplate(ABC* t) = "[<if((ABC*) `a<ABC* _>` := t){>yes<}>]";

test bool wildcardStarHoleInIfTemplate1() = ifTemplate((ABC*) `abc`) == "[yes]";
test bool wildcardStarHoleInIfTemplate2() = ifTemplate((ABC*) `bc`) == "[]";

str ifElseTemplateMany(ABC* t) = "<if((ABC*) `<ABC* x>a<ABC* y>` := t){><x>-<y><}else{>no<}>";

test bool starHolesInIfElseTemplate1() = ifElseTemplateMany((ABC*) `babac`) == "b-bac";
test bool starHolesInIfElseTemplate2() = ifElseTemplateMany((ABC*) `bcb`) == "no";

str ifTemplateMany(ABC* t) = "[<if((ABC*) `<ABC* x>a<ABC* y>` := t){><x>-<y><}>]";

test bool starHolesInIfTemplate1() = ifTemplateMany((ABC*) `babac`) == "[b-bac]";
test bool starHolesInIfTemplate2() = ifTemplateMany((ABC*) `bcb`) == "[]";

str ifElseTemplateBacktrack(ABC* t) = "<if((ABC*) `<ABC* x>a<ABC* _>` := t, "<x>" == "ba"){><x><}else{>no<}>";

test bool backtrackInIfElseTemplate1() = ifElseTemplateBacktrack((ABC*) `baaa`) == "ba";
test bool backtrackInIfElseTemplate2() = ifElseTemplateBacktrack((ABC*) `cac`) == "no";
