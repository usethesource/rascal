module lang::rascal::tests::concrete::Matching

import List;
import Node;
import ParseTree;

syntax A = a: "a";

syntax As = as: A+ alist;

syntax C = c: A a "x" As as;

syntax D = d: "d" | e: "e" D d;

syntax Ds = ds: {D ","}+ dlist;

start syntax S = s: A a;

lexical L = [b]+;

syntax O = opt: "o" A? oa;

syntax X = "plus" {A ","}+ l1 | "star" {A ","}* l2;

layout W = [\ ]*;

int f({A ","}* l) = size([x | A x <- l]);

test bool plusToStar() = f(([X] "plus a,a").l1) == 2;

test bool plusToStarIndirect() {
  {A ","}+ x = ([X] "plus a,a").l1;
  
  return f(x) == 2;
}

test bool testIs(){
    pt = parse(#A, "a");
    return a() := pt && pt is a;
}

test bool testAs(){
    pt = parse(#As, "aaa");
    return as(al) := pt && pt is as && pt.alist == al;
}

test bool testMatchC(){
    pt = parse(#C, "axaaa");
    return c(A _, As _) := pt;
}

test bool testFieldSelectC(){
    pt = parse(#C, "axaaa");
    return c(A a, As _) := pt && pt.a == a;
}
test bool testFieldSelectC2(){
    pt = parse(#C, "axaaa");
    return c(A _, As as) := pt && pt.as == as;
}

@ignoreInterpreter{Feature is not implemented}
test bool testConcreteListC1(){
    pt = parse(#C, "axaaa");
    return c(A _, As as) := pt && unsetRec(as.alist[0]) == unsetRec([A]"a"); // unset src keywords
}

test bool testConcreteListC2(){
    pt = parse(#C, "axaaa");
    return c(A _, As as) := pt && size([x | x <- as.alist]) == 3;
}

@ignoreInterpreter{Feature is not implemented}
test bool testConcreteListD1(){
    pt = parse(#Ds, "d,d");
    return Ds ds := pt && (unsetRec(ds.dlist[0]) == unsetRec([D]"d"));  // unset src keywords
}

test bool testConcreteListD2(){
    pt = parse(#Ds, "d,d");
    return Ds ds := pt && size([x | x <- ds.dlist]) == 2;
}

bool dispatch(e(D _)) = true;
bool dispatch(d()) = false;

test bool dispatchTest() = dispatch((D) `ed`) && !dispatch((D) `d`);

// Match the constructors of Tree directly against a value with a nonterminal type

test bool applOnSort() = appl(prod(label("c", sort("C")), _, _), _) := [C] "axaaa";

test bool applOnSortWrongLabel() = !(appl(prod(label("a", _), _, _), _) := [C] "axaaa");

test bool applOnSortBindsArgs() {
    C pt = [C] "axaaa";
    return appl(Production p, list[Tree] args) := pt && p == pt.prod && args == pt.args && size(args) == 5;
}

test bool applOnSortArgsPattern() = appl(_, [Tree first, *_, Tree last]) := [C] "axaaa" && "<first>" == "a" && "<last>" == "aaa";

test bool applOnSortNested() = appl(_, [appl(prod(label("a", _), _, _), _), *_]) := [C] "axaaa";

test bool applOnSortBacktracks() 
    = [ "<x>" | appl(_, [*_, x:appl(prod(label(_, _), _, _), _), *_]) := [C] "axaaa" ] == ["a", "aaa"];

test bool applOnSortSrc() {
    C pt = [C] "axaaa";
    return appl(_, _, src=loc l) := pt && l == pt.src;
}

test bool applOnStart() {
    start[S] pt = [start[S]] " a ";
    return appl(prod(\start(_), _, _), [_, Tree t, _]) := pt && "<t>" == "a";
}

test bool applOnTopOfStart() = appl(prod(label("s", _), _, _), _) := ([start[S]] " a ").top;

test bool applOnLexical() = appl(prod(lex("L"), _, _), [_]) := [L] "bbb";

test bool applOnPlusList() = appl(regular(\iter-seps(_, [layouts(_)])), args) := ([As] "aaa").alist && size(args) == 5;

test bool applOnSeparatedList() = appl(regular(\iter-seps(_, _)), args) := ([Ds] "d,d").dlist && size(args) == 5;

test bool applOnOptional() 
    =  appl(regular(\opt(_)), [_]) := ([O] "oa").oa 
    && appl(regular(\opt(_)), []) := ([O] "o").oa;

test bool ambOnUnambiguousSort() = !(amb(_) := [C] "axaaa");

test bool charOnSort() = !(char(_) := [C] "axaaa");

test bool applOnSortInSwitch() {
    switch([C] "axaaa") {
        case appl(prod(label("a", _), _, _), _): return false;
        case appl(p, _): return p is prod;
    }
    return false;
}

test bool labelOnSortInSwitch() {
    switch([C] "axaaa") {
        case appl(prod(label("a", _), _, _), _): return false;
        case c(_, _): return true;
    }
    return false;
}

str applLabel(appl(prod(label(str l, _), _, _), _)) = l;
default str applLabel(Tree _) = "none";

test bool applAsParameter() = applLabel([C] "axaaa") == "c" && applLabel([L] "b") == "none";

test bool applInGenerator() = [ l | A x <- ([As] "aaa").alist, appl(prod(label(l, _), _, _), _) := x ] == ["a", "a", "a"];
