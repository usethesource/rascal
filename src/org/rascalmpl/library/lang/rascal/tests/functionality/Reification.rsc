@contributor{Jurgen Vinju}
@contributor{Paul Klint}
module lang::rascal::tests::functionality::Reification

import ParseTree;
import Set;

// used by reifyParametrizedAdtNextToEmptySymbol
syntax EmptyProg = "x" ();

data P = prop(str name) | and(P l, P r) | or(P l, P r) | not(P a) | t() | f() | axiom(P mine = t());
data D[&T] = d1(&T fld);

test bool reifyBool() = #bool.symbol == \bool();
test bool reifyStr() = #str.symbol == \str();
test bool reifyInt() = #int.symbol == \int();
test bool reifyReal() = #real.symbol == \real();
test bool reifyRat() = #rat.symbol == \rat();
test bool reifyNum() = #num.symbol == \num();
test bool reifyLoc() = #loc.symbol == \loc();
test bool reifyDatetime() = #datetime.symbol == \datetime();
test bool reifyNode() = #node.symbol == \node();
test bool reifyVoid() = #void.symbol == \void();
test bool reifyValue() = #value.symbol == \value();
test bool reifyList() = #list[int].symbol == \list(\int());
test bool reifySet() = #set[int].symbol == \set(\int());

@ignoreInterpreter{Not implemented}
@ignoreCompiler{Not implemented}
test bool reifyBag() = #bag[int].symbol == \bag(\int());

test bool reifyMap() = #map[int,str].symbol == \map(\int(),\str());
test bool reifyMapWithLabels() = #map[int k,str v].symbol == \map(label("k",\int()),label("v",\str()));

test bool reifyFunction() = #int (int).symbol == \func(\int(),[\int()],[]);
test bool reifyFunctionWithLabel() = #int (int a).symbol == \func(\int(),[label("a", \int())],[]);

test bool reifyParameter() = #&T.symbol == \parameter("T", \value());
test bool reifyParameterWithBound() = #&T <: list[&U].symbol == \parameter("T", \list(\parameter("U",\value())));
test bool reifyParameterWithNestedBound() = #&T <: list[&U <: int].symbol == \parameter("T", \list(\parameter("U",\int())));
test bool reifyListOfParameterWithBound() = #list[&T <: num].symbol == \list(\parameter("T", \num()));
test bool reifyMapOfParametersWithBound() = #map[&K <: num, &V <: str].symbol == \map(\parameter("K", \num()), \parameter("V", \str()));

// In a pattern, a type parameter with bound only matches values of its bound
bool matchesBound(value v) = &U <: num _ := v;
test bool parameterWithBoundInPattern() = matchesBound(3) && matchesBound(2.5) && !matchesBound("a");

test bool reifyTuple() = #tuple[int,str].symbol == \tuple([\int(),\str()]);
test bool reifyTupleWithLabels() = #tuple[int a,str b].symbol == \tuple([\label("a", \int()), \label("b", \str())]);

test bool reifyRel() = #rel[int, int].symbol == \set(\tuple([\int(),\int()]));
test bool reifyRelWithLabels() = #rel[int a, int b].symbol == \set(\tuple([label("a", \int()),label("b", \int())]));

test bool reifyLrel() = #lrel[int, int].symbol == \list(\tuple([\int(),\int()]));
test bool reifyLrelWithLabels() = #lrel[int a, int b].symbol == \list(\tuple([label("a", \int()),label("b", \int())]));

test bool reifyReified1() = #type[int].symbol == \reified(\int());
test bool reifyReified2() = #type[P].symbol == \reified(\adt("P", []));
test bool reifyReified3() = #type[D[int]].symbol == \reified(\adt("D", [\int()]));

test bool everyTypeCanBeReifiedWithoutExceptions(&T u) = _ := typeOf(u);

test bool allConstructorsAreDefined() 
  = size(#P.definitions[adt("P",[])].alternatives) == 7;

test bool allConstructorsForAnAlternativeDefineTheSameSort() 
  = !(/choice(def, /cons(label(_,def),_,_,_)) !:= #P.definitions);
  
test bool typeParameterReificationIsStatic1(&F _) = #&F.symbol == \parameter("F",\value());
test bool typeParameterReificationIsStatic2(list[&F] _) = #list[&F].symbol == \list(\parameter("F",\value()));

@ignore{issue #1007}
// Fails for:
// Type parameters:
// 	&T<:list[&F] => list[void]
// 	&F => void
// Actual parameters:
// 	list[void] =>[]
test bool typeParameterReificationIsStatic3(&T <: list[&F] f) = #&T.symbol == \parameter("T", \list(\parameter("F",\value())));

test bool dynamicTypesAreAlwaysGeneric(value v) = !(type[value] _ !:= type(typeOf(v),()));

// New tests which can be enabled after succesful bootstrap
data P(int size = 0);

@ignore{To be investigated}
test bool allConstructorsHaveTheCommonKwParam()
  =  all(/choice(def, /cons(_,_,kws,_)) := #P.definitions, label("size", \int()) in kws);
   
@ignoreCompiler{To be investigated}  
test bool axiomHasItsKwParam()
  =  /cons(label("axiom",_),_,kws,_) := #P.definitions && label("mine", \adt("P",[])) in kws;  

@ignore{To be investigated}  
test bool axiomsKwParamIsExclusive()
  =  all(/cons(label(!"axiom",_),_,kws,_) := #P.definitions, label("mine", \adt("P",[])) notin kws);

// Regression: reifying an instantiated parametrized ADT used to fail when the
// definitions also contained a symbol without a name, such as empty()
data ModelWithEmpty = modelWithEmpty(D[int] w, EmptyProg p);

test bool reifyParametrizedAdtNextToEmptySymbol()
  = #ModelWithEmpty.symbol == \adt("ModelWithEmpty", []);


// Regression: the definitions of a reified type should only contain the types that are reachable
// from that type, and not all parametrized data types (such as D) that happen to be visible
data D2[&T] = d2(D[&T] nested);
data HasD = hasD(D[int] d);
data HasKwD(D[str] d = d1("")) = hasKwD();
data NoD = noD(int n);

set[Symbol] definedSymbols(type[value] t) = t.definitions<0>;

Symbol genericD = \adt("D", [\parameter("T", \value())]);
Symbol genericD2 = \adt("D2", [\parameter("T", \value())]);

test bool basicTypeHasNoDefinitions() = #int == type(\int(), ());
test bool listTypeHasNoDefinitions() = #list[int] == type(\list(\int()), ());
test bool mapTypeHasNoDefinitions() = definedSymbols(#map[str,value]) == {};
test bool functionTypeHasNoDefinitions() = definedSymbols(#int (str)) == {};
test bool adtHasOnlyItsOwnDefinition() = definedSymbols(#NoD) == {\adt("NoD", [])};

test bool parametrizedAdtHasDefinition() = definedSymbols(#D[int]) == {genericD};
test bool parametrizedAdtInListHasDefinition() = definedSymbols(#list[D[int]]) == {genericD};
test bool nestedInstantiationHasDefinition() = definedSymbols(#D[D[real]]) == {genericD};
test bool parametrizedAdtInParametrizedAdt() = definedSymbols(#D2[int]) == {genericD, genericD2};
test bool parametrizedAdtInField() = definedSymbols(#HasD) == {\adt("HasD", []), genericD};
test bool parametrizedAdtInKeywordField() = definedSymbols(#HasKwD) == {\adt("HasKwD", []), genericD};

// Regression: common keyword fields are part of all constructors
data CommonKw(int c1 = 1) = commonKw1(int k = 2) | commonKw2();
data CommonKw(str c2 = "");

set[Symbol] keywordFields(type[value] t, str consName)
  = { *kws | /cons(label(consName, _), _, kws, _) := t.definitions };

test bool commonAndOwnKeywordFields()
  = keywordFields(#CommonKw, "commonKw1") == {label("c1", \int()), label("c2", \str()), label("k", \int())};
test bool onlyCommonKeywordFields()
  = keywordFields(#CommonKw, "commonKw2") == {label("c1", \int()), label("c2", \str())};
