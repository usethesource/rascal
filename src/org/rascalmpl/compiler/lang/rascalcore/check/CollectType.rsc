@license{
Copyright (c) 2018-2025, NWO-I CWI, Swat.engineering and Paul Klint
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice,
this list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice,
this list of conditions and the following disclaimer in the documentation
and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
POSSIBILITY OF SUCH DAMAGE.
}
@contributor{Mark Hills - Mark.Hills@cwi.nl (CWI)}
@contributor{Paul Klint - Paul.Klint@cwi.nl (CWI)}
// @bootstrapParser commented out for bootstrapping purposes
module lang::rascalcore::check::CollectType

/*
    Check type declarations
*/



import lang::rascalcore::check::BasicRascalConfig;

import lang::rascal::\syntax::Rascal;
import lang::rascalcore::agrammar::definition::Symbols;
import lang::rascalcore::agrammar::definition::Characters;
import lang::rascalcore::agrammar::definition::Literals;
import lang::rascalcore::check::ScopeInfo;

import IO;
import List;
import Node;
import Set;
import String;

extend lang::rascalcore::check::ATypeInstantiation;

void collect(current: (Type) `( <Type tp> )`, Collector c){
    c.fact(current, tp);
    collect(tp, c);
}

// ---- basic types -----------------------------------------------------------

@doc{Convert from the concrete to the abstract representations of Rascal basic types.}

void collect(BasicType bt, Collector c) { collectBasicType(bt, c); }

// ---- bool
void collectBasicType(current: (BasicType)`bool`, Collector c){ c.fact(current, abool()); }

// ---- int
void collectBasicType(current: (BasicType)`int`, Collector c){ c.fact(current, aint()); }

// ---- rat
void collectBasicType(current: (BasicType)`rat`, Collector c){ c.fact(current, arat()); }

// ---- real
void collectBasicType(current: (BasicType)`real`, Collector c){ c.fact(current, areal()); }

// ---- num
void collectBasicType(current: (BasicType)`num`, Collector c){ c.fact(current, anum()); }

// ---- str
void collectBasicType(current: (BasicType)`str`, Collector c){ c.fact(current, astr()); }

// ---- value
void collectBasicType(current: (BasicType)`value`, Collector c){ c.fact(current, avalue()); }

// ---- node
void collectBasicType(current: (BasicType)`node`, Collector c){ c.fact(current, anode([])); }

// ---- void
void collectBasicType(current: (BasicType)`void`, Collector c){ c.fact(current, avoid()); }

// ---- loc
void collectBasicType(current: (BasicType)`loc`, Collector c){ c.fact(current, aloc()); }

// ---- datetime
void collectBasicType(current: (BasicType)`datetime`, Collector c){ c.fact(current, adatetime()); }

default void collectBasicType(BasicType bt, Collector c) { c.report(error(bt, "Illegal use of type `<bt>`")); }

// ---- TypeArgs -------------------------------------------------------------

void collect(current: (TypeArg) `<Type tp>`, Collector c){
    //c.push(currentAdt, <current, [tp], c.getScope()>);
        collect(tp, c);
    //c.pop(currentAdt);
    c.fact(current, tp);
}

void collect(current: (TypeArg) `<Type tp> <Name name>`, Collector c){
    //c.push(currentAdt, <current, [tp], c.getScope()>);
        collect(tp, c);
    //c.pop(currentAdt);
    try {
        c.fact(name, c.getType(tp)[alabel=unescape("<name>")]);
    } catch TypeUnavailable(): {
        c.calculate("TypeArg <name>", name, [tp], AType(Solver s){
           return (s.getType(tp)[alabel=unescape("<name>")]);
         });
    }
    c.fact(current, name);
}
// ---- structured types ------------------------------------------------------

@doc{Convert structured types, such as list<<int>>. Check here for certain syntactical
conditions, such as: all field names must be distinct in a given type; lists require
exactly one type argument; etc.}

public list[&T] dup(list[&T] lst) {
  done = {};
  return for (e <- lst, e notin done) {
    done = done + {e};
    append e;
  }
}

// ---- list

void collect(current:(Type)`list [ < {TypeArg ","}+ tas > ]`, Collector c){
   targs = [ta | ta <- tas];

   collect(targs[0], c);
   try {
        dt = c.getType(targs[0]);
        if (!isEmpty(dt.alabel)) {
            c.report(warning(tas, "Element name `<dt.alabel>` ignored"));
        }
        c.fact(current, makeListType(dt));
   } catch TypeUnavailable():{
        c.calculate("list type", current, targs,
            AType(Solver s){
                dt = s.getType(targs[0]);
                if (!isEmpty(dt.alabel)) {
                    s.report(warning(tas, "Element name `<dt.alabel>` ignored"));
                }
                return makeListType(dt);
            });
   }
   if(size(targs) != 1){
        c.report(error(current, "Type `list` should have one type argument"));
   }
}

// ---- set

void collect(current:(Type)`set [ < {TypeArg ","}+ tas > ]`, Collector c){
    targs = [ta | ta <- tas];
    collect(targs[0], c);

    try {
        dt = c.getType(targs[0]);
        if (!isEmpty(dt.alabel)) {
            c.report(warning(tas, "Element name `<dt.alabel>` ignored"));
        }
        c.fact(current, makeSetType(dt));
    } catch TypeUnavailable():{
        c.calculate("set type", current, targs,
            AType(Solver s){
                dt = s.getType(targs[0]);
                if (!isEmpty(dt.alabel)) {
                    s.report(warning(tas, "Element name `<dt.alabel>` ignored"));
                }
                return makeSetType(dt);
            });
    }
    if(size(targs) != 1){
        c.report(error(current, "Type `set` should have one type argument"));
    }
}

// ---- bag TODO

void collect(current:(Type)`bag [ < {TypeArg ","}+ tas > ]`, Collector c){
    targs = [ta | ta <- tas];
    collect(targs[0], c);
    try {
        c.fact(current, makeBagType(c.getType(targs[0])));
    } catch TypeUnavailable(): {
        c.calculate("bag type", current, targs, AType(Solver s){ return makeBagType(s.getType(targs[0])); });
    }
    if(size(targs) != 1){
        c.report(error(current, "Type `bag` should have one type argument"));
    }
}

// ---- map

tuple[list[FailMessage] msgs, AType atype] handleMapFields({TypeArg ","}+ tas, AType dt, AType rt){
    if (!isEmpty(dt.alabel) && !isEmpty(rt.alabel) && dt.alabel != rt.alabel) {
        return <[], makeMapType(dt, rt)>;
    } else if (!isEmpty(dt.alabel) && !isEmpty(rt.alabel) && dt.alabel == rt.alabel) {
        return <[error(tas,"Non-well-formed map type, labels must be distinct")], makeMapType(unset(dt, "alabel"),unset(rt,"alabel"))>;
    } else if (!isEmpty(dt.alabel) && isEmpty(rt.alabel)) {
        return <[warning(tas, "Field name `<dt.alabel>` ignored, field names must be provided for both fields or for none")], makeMapType(unset(dt, "alabel"),rt)>;
    } else if (isEmpty(dt.alabel) && !isEmpty(rt.alabel)) {
        return <[warning(tas, "Field name `<rt.alabel>` ignored, field names must be provided for both fields or for none")], makeMapType(dt, unset(rt, "alabel"))>;
    } else {
        return <[], makeMapType(dt,rt)>;
    }
}

void collect(current:(Type)`map [ < {TypeArg ","}+ tas > ]`, Collector c){
    targs = [ta | ta <- tas];

    if(size(targs) != 2){
        c.report(error(current, "Type `map` should have two type arguments"));
        c.fact(current, amap(avalue(), avalue()));
        return;
    }
    //c.push(currentAdt, <current, targs, c.getScope()>);
        collect(targs, c);
    //c.pop(currentAdt);

    try {
        <msgs, result> = handleMapFields(tas, c.getType(targs[0]), c.getType(targs[1]));
        for(m <- msgs) c.report(m);
        c.fact(current, result);
    } catch TypeUnavailable(): {
        c.calculate("map type", current, targs[0..2],
            AType(Solver s){
                <msgs, result> = handleMapFields(tas, s.getType(targs[0]), s.getType(targs[1]));
                for(m <- msgs) s.report(m);
                return result;
        });
    }

}

// ---- rel

tuple[list[FailMessage] msgs, AType atype] handleRelFields({TypeArg ","}+ tas, list[AType] fieldTypes){
    labelsList = [tp.alabel | tp <- fieldTypes];
    nonEmptyLabels = [ lbl | lbl <- labelsList, !isEmpty(lbl) ];
    distinctLabels = toSet(nonEmptyLabels);
    if (size(fieldTypes) == size(distinctLabels)){
        return <[], makeRelType(fieldTypes)>;
    } else if(size(distinctLabels) == 0) {
        return <[], makeRelType(fieldTypes)>;
    } else if (size(distinctLabels) != size(nonEmptyLabels)) {
        return <[error(tas, "Non-well-formed relation type, labels must be distinct")], makeRelType([unset(tp, "alabel") | tp <- fieldTypes])>;
    } else if (size(distinctLabels) > 0) {
        return <[warning(tas, "Field name ignored, field names must be provided for all fields or for none")], makeRelType([unset(tp, "alabel") | tp <- fieldTypes])>;
    }
    return <[], avoid()>;
}

void collect(current:(Type)`rel [ < {TypeArg ","}+ tas > ]`, Collector c){
    targs = [ta | ta <- tas];
    collect(tas, c);
    try {
        <msgs, result> = handleRelFields(tas,  [c.getType(ta) | ta <- targs]);
        for(m <- msgs) c.report(m);
        c.fact(current, result);
    } catch TypeUnavailable(): {
        c.calculate("rel type", current, targs,
            AType(Solver s){
                 <msgs, result> = handleRelFields(tas,  [s.getType(ta) | ta <- targs]);
                 for(m <- msgs) s.report(m);
                 return result;
            });
    }
}

// ---- lrel

tuple[list[FailMessage] msgs, AType atype] handleListRelFields({TypeArg ","}+ tas, list[AType] fieldTypes){
    labelsList = [tp.alabel | tp <- fieldTypes];
    nonEmptyLabels = [ lbl | lbl <- labelsList, !isEmpty(lbl) ];
    distinctLabels = toSet(nonEmptyLabels);
    if (size(fieldTypes) == size(distinctLabels)){
        return <[], makeListRelType(fieldTypes)>;
    } else if(size(distinctLabels) == 0) {
        return <[], makeListRelType(fieldTypes)>;
    } else if (size(distinctLabels) != size(nonEmptyLabels)) {
        return <[error(tas, "Non-well-formed list relation type, labels must be distinct")], makeListRelType([unset(tp, "alabel") | tp <- fieldTypes])>;
    } else if (size(distinctLabels) > 0) {
        return <[warning(tas, "Field name ignored, field names must be provided for all fields or for none")], makeListRelType([unset(tp, "alabel") | tp <- fieldTypes])>;
    }
    return <[], avoid()>;
}

void collect(current:(Type)`lrel [ < {TypeArg ","}+ tas > ]`, Collector c){
    targs = [ta | ta <- tas];
    collect(tas, c);
    try {
        <msgs, result> = handleListRelFields(tas,  [c.getType(ta) | ta <- targs]);
        for(m <- msgs) c.report(m);
        c.fact(current, result);
    } catch TypeUnavailable(): {
        c.calculate("lrel type", current, targs,
            AType(Solver s){
                 <msgs, result> = handleListRelFields(tas,  [s.getType(ta) | ta <- targs]);
                 for(m <- msgs) s.report(m);
                 return result;
            });
    }
}

// ---- tuple

tuple[list[FailMessage] msgs, AType atype] handleTupleFields({TypeArg ","}+ tas, list[AType] fieldTypes){
    labelsList = [tp.alabel | tp <- fieldTypes];
    nonEmptyLabels = [ lbl | lbl <- labelsList, !isEmpty(lbl) ];
    distinctLabels = toSet(nonEmptyLabels);
    msgs = [];
    for(int i <- index(fieldTypes)){
        if(isVoidAType(fieldTypes[i])){
            msgs += error(tas, "Non-well-formed tuple type, field #%v should not be `void`", i);
        }
    }
    
    if (size(fieldTypes) == size(distinctLabels)){
        return <msgs, makeTupleType(fieldTypes)>;
    } else if(size(distinctLabels) == 0) {
        return <msgs, makeTupleType(fieldTypes)>;
    } else if (size(distinctLabels) != size(nonEmptyLabels)) {
        return <msgs+[error(tas, "Non-well-formed tuple type, labels must be distinct")], makeTupleType([unset(tp, "alabel") | tp <- fieldTypes])>;
    } else if (size(distinctLabels) > 0) {
        return <msgs+[warning(tas, "Field name ignored, field names must be provided for all fields or for none")], makeTupleType([unset(tp, "alabel") | tp <- fieldTypes])>;
    }
    return <msgs, avoid()>;
}

void collect(current:(Type)`tuple [ < {TypeArg ","}+ tas > ]`, Collector c){
    targs = [ta | ta <- tas];
    collect(tas, c);
    try {
        <msgs, result> = handleTupleFields(tas, [c.getType(ta) | ta <- targs]);
        for(m <- msgs) c.report(m);
        c.fact(current, result);
    } catch TypeUnavailable():{
        c.calculate("tuple type", current, targs,
            AType(Solver s){
                <msgs, result> = handleTupleFields(tas, [s.getType(ta) | ta <- targs]);
                for(m <- msgs) s.report(m);
                return result;
            });
    }
}

// ---- type

tuple[list[FailMessage] msgs, AType atype] handleTypeField({TypeArg ","}+ tas, AType fieldType){
    if (!isEmpty(fieldType.alabel)) {
        return <[warning(tas, "Field name `<fieldType.alabel>` ignored")], areified(fieldType)>;
    } else {
        return <[], areified(fieldType)>;
    }
}

void collect(current:(Type)`type [ < {TypeArg ","}+ tas > ]`, Collector c){
    targs = [ta | ta <- tas];
    collect(targs[0], c);

    try {
        <msgs, result> = handleTypeField(tas, c.getType(targs[0]));
        for(m <- msgs) c.report(m);
        c.fact(current, result);
    } catch TypeUnavailable(): {
        c.calculate("type type", current, targs[0..1],
            AType(Solver s){
                <msgs, result> = handleTypeField(tas,  s.getType(targs[0]));
                for(m <- msgs) s.report(m);
                return result;
             });
    }
    if(size(targs) != 1){
        c.report(error(current, "Non-well-formed type, type should have one type argument"));
    }
}

// ---- function type ---------------------------------------------------------

tuple[list[FailMessage] msgs, AType atype] handleFunctionType({TypeArg ","}* tas, AType returnType, list[AType] argTypes){
    // there can exist no functions that take a void parameter, 
    // hence types with those void parameters represent an _empty set_ of values, 
    // hence such function types are equivalent to `void`
    msgs = [];
    for(int i <- index(argTypes)){
        if(isVoidAType(argTypes[i])){
            msgs += error(tas, "Non-well-formed function type, argument #%v should not be `void`", i);
        }
    }
    return isEmpty(msgs) ? <[], afunc(returnType, argTypes, [])> : <msgs, avoid()>;
}

@doc{Convert Rascal function types into their abstract representation.}
void collect(current: (FunctionType) `<Type t> ( <{TypeArg ","}* tas> )`, Collector c) {

    //println("collect: <current>");
    // return type, any type parameters should be closed
    beginUseTypeParameters(c, closed=true);
        collect(t, c);
    endUseTypeParameters(c);

    targs = [ta | ta <- tas];

    // When a function type occurs in a body, just use closed type parameters
    beginDefineOrReuseTypeParameters(c,closed=false);
        for(targ <- targs){
            collect(targ, c);
        }
    endDefineOrReuseTypeParameters(c);

    c.calculate("function type", current, t + targs,
        AType(Solver s){
            <msgs, result> = handleFunctionType(tas, s.getType(t), [s.getType(ta) | ta <- targs]);
            for(m <- msgs) s.report(m);
            s.fact(current, result);
            return result;
        });
}

// ---- user defined type -----------------------------------------------------

@synopsis{reusable function for the many cases that we have to handle the use of a name of a type}
tuple[list[FailMessage] msgs, AType atype] handleUserType(QualifiedName n, AType baseType){
    if(aadt(adtName, _, _) := baseType){
        nformals = size(baseType.parameters);
        if(nformals > 0) return <[error(n, "Expected %v type parameter(s) for %q, found 0", nformals, adtName)], baseType>;
        return <[], baseType>;
    } else if(aalias(aname, _, aliased) := baseType){
        nformals = size(baseType.parameters);
        msgs = [];
        if(nformals > 0) msgs += error(n, "Expected %v type parameter(s) for %q, found 0", nformals, aname);
        neededTypeParams = collectRascalTypeParams(aliased);
        if(!isEmpty(neededTypeParams))
           msgs += error(n, "Type variables in aliased type %t are unbound", aliased);
        return<msgs, aliased>;
    } else if (overloadedAType({<_,_,aadt(str name, ps, _)>, *_}) := baseType) {
        return <[error(n, "<n> is not uniquely resolvable.", 
                     causes=[info("<prettySyntaxRole(name, sr)>", l) | <loc l,_,aadt(_,_, SyntaxRole sr)> <- baseType.overloads],
                     fixes=[action(edits=[changed(n.src.top, [replace(n.src, "<prettySyntaxRole(name, sr)>")])], title="Pick <prettySyntaxRole(name, sr)>") | <_,_,aadt(_,_, SyntaxRole sr)> <- baseType.overloads]
                )],
                 aadt(name, ps, illegalSyntax())>;
    } else {
        return <[], baseType>;
    }
}

@synopsis{Convert Rascal user types into their abstract representation.}
void collect(current:(UserType) `<QualifiedName n>`, Collector c){
    <qualifier, base> = splitQualifiedName(n);
    if(isEmpty(qualifier)){
        c.use(n, {dataId(), aliasId(), lexicalId(), nonterminalId(), keywordId(), layoutId()});
    } else {
        c.useQualified([qualifier, base], n, {dataId(), aliasId(), lexicalId(), nonterminalId(), keywordId(), layoutId()}, dataOrSyntaxRoles + {moduleId()});
    }

    collectTypeWithoutParameters(current, c);
}

void collectTypeWithoutParameters(current:(UserType) `<QualifiedName n>`, Collector c) {
    try {
        <msgs, result> = handleUserType(n,  c.getType(n));
        for(m <- msgs) c.report(m);
        c.fact(current, result);
    } catch TypeUnavailable():

    c.calculate("type without parameters", current, [n],
        AType(Solver s){
            <msgs, result> = handleUserType(n, s.getType(n));
            for(m <- msgs) s.report(m);
            return result;
        }
    );
}

@synopsis{special casing without using defaults}

void collectNameInRoleContext(Type t: (Type) `<UserType u>`, Collector c, set[IdRole] roles) = collectNameInRoleContext(u, c, roles);
void collectNameInRoleContext(Type t: (Type) `<Sym u>`, Collector c, set[IdRole] _roles) = collect(u, c);

default void collectNameInRoleContext(Type t, Collector c, set[IdRole] _roles) = collect(t, c);

@synopsis{Convert Rascal user types into their abstract representation, but with a given IdRole context}
void collectNameInRoleContext(current:(UserType) `<QualifiedName n>`, Collector c, set[IdRole] roles){
    <qualifier, base> = splitQualifiedName(n);
    if(isEmpty(qualifier)){
        c.use(n, roles);
    } else {
        c.useQualified([qualifier, base], n, roles, roles + {moduleId()});
    }

    collectTypeWithoutParameters(current, c);
}

void collectNameInRoleContext(current:(UserType) `<QualifiedName n>[ <{Type ","}+ ts> ]`, Collector c, set[IdRole] roles) {
    <qualifier, base> = splitQualifiedName(n);
    if(isEmpty(qualifier)){
        c.use(n, roles);
    } else {
        c.useQualified([qualifier, base], n, roles, roles + {moduleId()});
    }
    
    collectTypeWithParameters(current, c);
    collect(ts, c);
}

void collectTypeWithParameters(current:(UserType) `<QualifiedName n>[ <{Type ","}+ ts> ]`, Collector c) {
    actuals = [t | t <- ts];

    c.calculate("parameterized type with parameters", current, n + actuals,
        AType(Solver s){
            return handleParameterizedUserType(n, ts, s.getType(n), s);
    });
}

@synopsis{reusable function for the cases that we have to handle the use of a name of a parameterized type, like `List[int]`}
AType handleParameterizedUserType(QualifiedName n, {Type ","}+ ts, AType baseType, Solver s) {
    actuals = [t | t <- ts];
    nactuals = size(actuals);
    if(aadt(adtName, params, _) := baseType){
        nformals = size(baseType.parameters);
        if(nactuals != nformals) s.report(error(ts, "Expected %v type parameter(s) for %v, found %v", nformals, adtName, nactuals));
        bindings = (params[i].pname : s.getType(actuals[i]) | i <- index(params));
        return instantiateRascalTypeParameters(ts, baseType, bindings, s);
    } else if(aalias(aname, params, aliased) := baseType){
        nformals = size(baseType.parameters);
        if(nactuals != nformals) s.report(error(ts, "Expected %v type parameter(s) for %v, found %v", nformals, aname, nactuals));

        bindings = (params[i].pname : s.getType(actuals[i]) | i <- index(params));
        return instantiateRascalTypeParameters(ts, aliased, bindings, s);
    }
    s.report(error(n, "Type has no formal type parameters, found %v actual parameter(s)", nactuals));
    return avoid();
}

void collect(current:(UserType) `<QualifiedName n>[ <{Type ","}+ ts> ]`, Collector c){
    <qualifier, base> = splitQualifiedName(n);
    if(isEmpty(qualifier)){
        c.use(n, {dataId(), aliasId(), lexicalId(), nonterminalId(), keywordId(), layoutId()});
    } else {
        c.useQualified([qualifier, base], n, {dataId(), aliasId(), lexicalId(), nonterminalId(), keywordId(), layoutId()}, dataOrSyntaxRoles + {moduleId()});
    }
    
    collectTypeWithParameters(current, c);
    collect(ts, c);
}

// ---- Sym types -------------------------------------------------------------

// ---- named non-terminals

void collect(current:(Sym) `<Nonterminal n>`, Collector c){
    c.use(n, syntaxRoles);
    c.require("non-parameterized <n>", current, [n],
        void(Solver s){
            base = getSyntaxType(n, s);
            s.requireTrue(isNonTerminalAType(base), error(current, "Expected a non-terminal type, found %t", base));
            nexpected = size(getADTTypeParameters(base));
            s.requireTrue(nexpected == 0, error(current, "Expected %v type parameter(s) for %q, found 0", nexpected, getADTName(base)));
        });
    //c.fact(current, n);
}

void collect(current:(Sym) `& <Nonterminal n>`, Collector c){
    pname = prettyPrintName("<n>");

    if(<true, bool closed> := defineOrReuseTypeParameters(c)){
        if(c.isAlreadyDefined(pname, n)){
            c.use(n, {typeVarId() });
            //println("Use <pname> at <current@\loc>");
        } else {
            c.define(n, typeVarId(), n, defType(aparameter(pname,treeType, closed=closed)));
            //println("Define <pname> at <current@\loc>");
        }
        c.fact(current, n);
        return;
    }  else
    if(<true, bool _> := useTypeParameters(c)){
        c.use(n, {typeVarId() });
        //println("Use <pname> at <current@\loc>");
        c.fact(current, n);
        return;
    }

    c.fact(current, aparameter(prettyPrintName("<n>"),treeType,closed=true));
}

void collect(current:(Sym) `<Nonterminal n>[ <{Sym ","}+ parameters> ]`, Collector c){
    params = [p | p <- parameters];
    c.use(n, syntaxRoles);
    c.calculate("parameterized <n>", current, n + params,
        AType(Solver s) {
            base = getSyntaxType(n, s);
            s.requireTrue(isParameterizedNonTerminalType(base), error(current, "Expected a non-terminal type, found %t", base));
            nexpected = size(getADTTypeParameters(base)); nparams = size(params);
            s.requireTrue(nexpected == nparams, error(current, "Expected %v type parameter(s) for %q, found %v", nexpected, getADTName(base), nparams));
            base.parameters = [s.getType(p) | p <- params]; // TODO: what to do when base == start(...)?
            return base;
        });
    beginDefineOrReuseTypeParameters(c, closed=false);
        collect(params, c);
    endDefineOrReuseTypeParameters(c);
}

void collect(current:(Sym) `start [ <Nonterminal n> ]`, Collector c){
    c.use(n, syntaxRoles);
    c.calculate("start <n>", current, [n],
        AType(Solver s){
            adtType = getSyntaxType(n, s);
            s.requireTrue(isNonTerminalAType(adtType), error(current, "Expected a non-terminal type, found %t", adtType));
            return \start(adtType, contextFreeSyntax());
        });
    collect(n, c);
}

void collect(current:(Sym) `<Sym symbol> <NonterminalLabel n>`, Collector c){
    un = prettyPrintName("<n>");
    md5Contrib = [];
    if(!isEmpty(c.getStack(currentAlternative)) && <SyntaxDefinition adt, str cname, syms> := c.top(currentAlternative)){
        md5Contrib += [adt.defined, cname, syms];
    } else {
        throw "Cannot compute md5 for <current>";
    }

    // NB: by induction a non-terminal role is already required for symbol:
    //   * either it is a Nonterminal name and the rule for Nonterminal covers this requirement
    //   * or it is a more complex Sym which are non-terminals by definition

    c.define(n, fieldId(), n, defType([symbol],
        AType(Solver s){
            return s.getType(symbol)[alabel=un];
        })[md5=normalizedMD5Hash([*md5Contrib, current])]);

    c.fact(current, n);
    collect(symbol, c);
}

// ---- literals

void collect(current:(Sym) `<Class cc>`, Collector c){
    c.fact(current, cc2ranges(cc));
}

void collect(current:(Sym) `<StringConstant l>`, Collector c){
    c.fact(current, AType::alit(unescapeLiteral(l)));
}

void collect(current:(Sym) `<CaseInsensitiveStringConstant l>`, Collector c){
    c.fact(current, AType::acilit(unescapeLiteral(l)));
}

// ---- regular expressions

bool isIterSym((Sym) `<Sym symbol>+`) = true;
bool isIterSym((Sym) `<Sym symbol>*`) = true;
bool isIterSym((Sym) `{ <Sym symbol> <Sym sep> }+`) = true;
bool isIterSym((Sym) `{ <Sym symbol> <Sym sep> }*`) = true;
default bool isIterSym(Sym sym) = false;

bool isIterStarSym((Sym) `<Sym symbol>*`) = true;
bool isIterStarSym((Sym) `{ <Sym symbol> <Sym sep> }*`) = true;
default bool isIterStarSym(Sym sym) = false;


bool isLexicalContext(Collector c){
    adtStack = c.getStack(currentAdt);
    if(!isEmpty(adtStack) && <Tree adt, list[KeywordFormal] _, _, _> := adtStack[0]){
        return !(adt is language);
    }
    return false;
}

void collect(current:(Sym) `<Sym symbol>+`, Collector c){
    if(isIterSym(symbol)) c.report(warning(current, "Nested iteration"));
    isLexical = isLexicalContext(c);
    c.calculate("iter", current, [symbol], AType(Solver s) {
        symbol_type = s.getType(symbol);
        return isLexical ? \iter(symbol_type, isLexical=true) : \iter(symbol_type);
        //return isLexical ? \iter(getSyntaxType(symbol, s), isLexical=true) : \iter(getSyntaxType(symbol, s));
    });
    collect(symbol, c);
}

void collect(current:(Sym) `<Sym symbol>*`, Collector c) {
    if(isIterSym(symbol)) c.report(warning(current, "Nested iteration"));
    isLexical = isLexicalContext(c);
    c.calculate("iterStar", current, [symbol], AType(Solver s) {
        symbol_type = s.getType(symbol);
        return isLexical ? \iter-star(symbol_type, isLexical=true) : \iter-star(symbol_type);
        //return isLexical ? \iter-star(getSyntaxType(symbol, s), isLexical=true) : \iter-star(getSyntaxType(symbol, s));
    });
    collect(symbol, c);
}

void collect(current:(Sym) `{ <Sym symbol> <Sym sep> }+`, Collector c){
    if(isIterSym(symbol)) c.report(warning(current, "Nested iteration"));
    isLexical = isLexicalContext(c);
    c.calculate("iterSep", current, [symbol, sep],
        AType(Solver s) {
            seps = [s.getType(sep)];
            validateSeparators(current, seps, s);
            symbol_type = s.getType(symbol);
            return isLexical ? \iter-seps(symbol_type, seps, isLexical=true) : \iter-seps(symbol_type, seps);
            //return isLexical ? \iter-seps(getSyntaxType(symbol, s), seps, isLexical=true) : \iter-seps(getSyntaxType(symbol, s), seps);
        });
    collect(symbol, sep, c);
}

void collect(current:(Sym) `{ <Sym symbol> <Sym sep> }*`, Collector c){
    if(isIterSym(symbol)) c.report(warning(current, "Nested iteration"));
    isLexical = isLexicalContext(c);
    c.calculate("iterStarSep", current, [symbol, sep],
        AType(Solver s) {
            seps = [s.getType(sep)];
            validateSeparators(current, seps, s);
            symbol_type = s.getType(symbol);
            return isLexical ? \iter-star-seps(symbol_type, seps, isLexical=true) : \iter-star-seps(symbol_type, seps);
            //return isLexical ? \iter-star-seps(getSyntaxType(symbol, s), seps, isLexical=true) : \iter-star-seps(getSyntaxType(symbol, s), seps);
        });
    collect(symbol, sep, c);
}

void validateSeparators(Tree current, list[AType] separators, Solver s){
    if(all(sep <- separators, isLayoutAType(sep)))
        s.report(warning(current, "At least one element of separators should be non-layout")); // TODO make error
    forbidConsecutiveLayout(current, separators, s);
}

void forbidConsecutiveLayout(Tree current, list[AType] symbols, Solver s){
    if([*_,t1, t2,*_] := symbols, isLayoutAType(t1), isLayoutAType(t2)){
       s.report(error(current, "Consecutive layout types %t and %t not allowed", t1, t2));
    }
}

void collect(current:(Sym) `<Sym symbol>?`, Collector c){
    c.calculate("optional", current, [symbol], AType(Solver s) { return \opt(s.getType(symbol)); });
    collect(symbol, c);
}

void collect(current:(Sym) `( <Sym first> | <{Sym "|"}+ alternatives> )`, Collector c){
    alts = first + [alt | alt <- alternatives];
    c.calculate("alternative", current, alts, AType(Solver s) { return AType::alt({s.getType(alt) | alt <- alts}); });
    collect(alts, c);
}

void collect(current:(Sym) `( <Sym first> <Sym+ sequence> )`, Collector c){
    seqs = first + [seq | seq <- sequence];
    c.calculate("sequence", current, seqs,
        AType(Solver s) {
            symbols = [s.getType(seq) | seq <- seqs];
            forbidConsecutiveLayout(current, symbols, s);
            return AType::seq(symbols);
        });
    collect(seqs, c);
}

void collect(current:(Sym) `()`, Collector c){
    c.fact(current, AType::aempty());
}

// ---- conditionals

void collect(current:(Sym) `<Sym symbol> @ <IntegerLiteral column>`, Collector c){
    c.calculate("column", current, [symbol], AType(Solver s) { return AType::conditional(s.getType(symbol), {ACondition::\a-at-column(toInt("<column>")) }); });
    collect(symbol, c);
}

void collect(current:(Sym) `<Sym symbol> $`, Collector c){
    c.calculate("end-of-line", current, [symbol], AType(Solver s) { return AType::conditional(s.getType(symbol), {ACondition::\a-end-of-line() }); });
    collect(symbol, c);
}

void collect(current:(Sym) `^ <Sym symbol>`, Collector c){
    c.calculate("begin-of-line", current, [symbol], AType(Solver s) { return AType::conditional(s.getType(symbol), {ACondition::\a-begin-of-line() }); });
    collect(symbol, c);
}

void collect(current:(Sym) `<Sym symbol> ! <NonterminalLabel n>`, Collector c){
    // TODO: c.use(n, {productionId()});
    un = unescape("<n>");
    c.calculate("except", current, [symbol], AType(Solver s) {
        res = AType::conditional(s.getType(symbol), {ACondition::\a-except(un) });
        return res;
    });
    collect(symbol, c);
}

bool isTerminalSym((Sym) `<Sym symbol> @ <IntegerLiteral _>`) = isTerminalSym(symbol);
bool isTerminalSym((Sym) `<Sym symbol> $`) = isTerminalSym(symbol);
bool isTerminalSym((Sym) `^ <Sym symbol>`) = isTerminalSym(symbol);
bool isTerminalSym((Sym) `<Sym symbol> ! <NonterminalLabel _>`) = isTerminalSym(symbol);
bool isTerminalSym((Sym) `<Sym symbol>  \>\> <Sym _>`) = isTerminalSym(symbol);
bool isTerminalSym((Sym) `<Sym symbol>  !\>\> <Sym _>`) = isTerminalSym(symbol);
bool isTerminalSym((Sym) `<Sym _>  \<\< <Sym symbol>`) = isTerminalSym(symbol);
bool isTerminalSym((Sym) `<Sym _>  !\<\< <Sym symbol>`) = isTerminalSym(symbol);

bool isTerminalSym((Sym) `<Sym symbol>?`) = isTerminalSym(symbol);
bool isTerminalSym((Sym) `( <Sym first> | <{Sym "|"}+ alternatives> )`)
= isTerminalSym(first) && all(alt <- alternatives, isTerminalSym(alt));
bool isTerminalSym((Sym) `(<Sym symbol1> <Sym symbol2>)`) = isTerminalSym(symbol1) && isTerminalSym(symbol2);

bool isTerminalSym((Sym) `()`) = true;
default bool isTerminalSym(Sym s) =  s is characterClass || s is literal || s is caseInsensitiveLiteral;

void collect(current:(Sym) `<Sym symbol>  \>\> <Sym match>`, Collector c){
   c.calculate("follow", current, [symbol, match],
        AType(Solver s) {
            s.requireTrue(isTerminalSym(match), warning(match, "Followed By (`\>\>`) requires literal or character class, found %v", match));
            return AType::conditional(s.getType(symbol), {ACondition::\follow(s.getType(match)) });
        });
   collect(symbol, match, c);
}

void collect(current:(Sym) `<Sym symbol>  !\>\> <Sym match>`, Collector c){
   c.calculate("notFollow", current, [symbol, match],
        AType(Solver s) {
            s.requireTrue(isTerminalSym(match), warning(match, "Not Followed By (`!\>\>`) requires literal or character class, found %v", match));
            return AType::conditional(s.getType(symbol), {ACondition::\not-follow(s.getType(match)) });
        });
   collect(symbol, match, c);
}

void collect(current:(Sym) `<Sym match>  \<\< <Sym symbol>`, Collector c){
   c.calculate("precede", current, [match, symbol],
        AType(Solver s) {
            s.requireTrue(isTerminalSym(match), warning(match, "Preceded By (`\<\<`) requires literal or character class, found %v", match));
            return AType::conditional(s.getType(symbol), {ACondition::\precede(s.getType(match)) });
        });
   collect(match, symbol, c);
}

void collect(current:(Sym) `<Sym match>  !\<\< <Sym symbol>`, Collector c){
   c.calculate("notPrecede", current, [match, symbol],
        AType(Solver s) {
            s.requireTrue(isTerminalSym(match), warning(match, "Not Preceded By (`!\<\<`) requires literal or character class, found %v", match));
            return AType::conditional(s.getType(symbol), {ACondition::\not-precede(s.getType(match)) });
        });
   collect(match, symbol, c);
}

void collect(current:(Sym) `<Sym symbol> \\ <Sym match>`, Collector c){
   c.calculate("exclude", current, [symbol, match],
        AType(Solver s) {
            t = s.getType(match);
            if(alit(_) !:= t && (t has syntaxRole && t.syntaxRole != keywordSyntax())){
                s.report(error(match, "Exclude (`\\`) requires keywords as right argument, found %t", match));
            }
            return AType::conditional(s.getType(symbol), {ACondition::\delete(s.getType(match)) });
        });
   collect(symbol, match, c);
}

void collect(Sym current, Collector c){
    throw "collect Sym, missed case <current>";
}

//public bool debugTP = false;
@doc{Convert Rascal type variables into their abstract representation.}

void collect(current:(TypeVar) `& <Name n>`, Collector c){
    pname = prettyPrintName(n);

    if(<true, bool closed> := defineOrReuseTypeParameters(c)){
        if(c.isAlreadyDefined(pname, n)){
            c.use(n, {typeVarId() });
            //if(debugTP)println("Use <pname> at <current@\loc>");
        } else {
            bound = avalue();
            if(isEmpty(c.getStack(currentAdt))){
                ;
             } else if(<Tree adt, _, _, _> := c.top(currentAdt)){
                bound = SyntaxDefinition _ := adt ? treeType : avalue();
            } else {
                throw "collect TypeVar: currentAdt not found";
            }
            c.define(n, typeVarId(), n, defType(aparameter(pname, bound, closed=closed)));
        }
        c.calculate("type parameter without bound", current, [n], AType (Solver s) { return s.getType(n)[closed=closed]; });
        return;

    } else if(<true, bool closed> := useTypeParameters(c)){
        c.use(n, {typeVarId() });
        //if(debugTP)println("Use <pname> at <current@\loc>, closed=<closed>");
        c.calculate("type parameter without bound", current, [n], AType (Solver s) { return s.getType(n)[closed=closed]; });
        return;
    } else {
        if(<true, rel[str, Type] tpbounds> := useBoundedTypeParameters(c)){
            if(tpbounds[pname]?){
                bnds = toList(tpbounds[pname]);
                //if(debugTP)println("collect: Adding calculator for <pname>");
                c.calculate("type parameter with bound", current, bnds,
                    AType(Solver s){
                        new_bnd = (avalue() | aglb(it, s.getType(bnd)) | bnd <- bnds);
                        return  aparameter(pname, new_bnd, closed=true);
                    });
            } else {
                //if(debugTP)println("collect: fact for <pname>, closed=<closed>");
                c.fact(current, aparameter(pname, avalue(), closed=true));
            }
            return;
        }
    }
    //if(debugTP)println("collect: postponing processing of <pname>");
}

void collect(current: (TypeVar) `& <Name n> \<: <Type tp>`, Collector c){
    pname = prettyPrintName(n);

    if(<true, bool closed> := defineOrReuseTypeParameters(c)){
        if(c.isAlreadyDefined(pname, n)){
            c.use(n, {typeVarId() });
            //if(debugTP)println("Use <pname> at <current@\loc>");
        } else {
            c.define(n, typeVarId(), n, defTypeCall([getLoc(tp)], AType(Solver s) {return aparameter(pname,s.getType(tp), closed=closed); }));
            //if(debugTP)println("Define <pname> at <current@\loc>");
        }
        c.calculate("type parameter, 1", current, [n, tp], AType (Solver s) { return s.getType(n)[closed=closed]; });
    } else if(<true, bool closed> := useTypeParameters(c)){
        c.use(n, {typeVarId() });
        c.calculate("type parameter, 2", current, [n, tp], AType (Solver s) { 
                return s.getType(n)[closed=closed]; });
        //if(debugTP)println("Use <pname> at <current@\loc>");
    } else if(<true, rel[str, Type] tpbounds> := useBoundedTypeParameters(c)){
        if(!isEmpty(tpbounds[pname])){
            bnds = toList(tpbounds[pname]);
            c.calculate("type parameter with bound, 1", n, bnds + [tp],
                AType(Solver s){
                    new_bnd = (avalue() | aglb(it, s.getType(bnd)) | bnd <- bnds);
                    return  aparameter(prettyPrintName(n), s.getType(new_bnd), closed=true);
                });
        } else {
            c.calculate("type parameter with bound, 2", n, [tp], AType(Solver s){ return  aparameter(prettyPrintName(n), s.getType(tp), closed=true); });
        }
        c.fact(current, tp);
     }

    collect(tp, c);
}

// syntax type modifiers

void collect(current: (Type) `data[<Type tp>]`, Collector c)
    = collectSyntaxRoleModifiers(dataSyntax(), current, tp, c, dataId());

void collect(current: (Type) `syntax[<Type tp>]`, Collector c) 
    = collectSyntaxRoleModifiers(contextFreeSyntax(), current, tp, c, nonterminalId());

void collect(current: (Type) `lexical[<Type tp>]`, Collector c)
    = collectSyntaxRoleModifiers(lexicalSyntax(), current, tp, c, lexicalId());

void collect(current: (Type) `keyword[<Type tp>]`, Collector c)
    = collectSyntaxRoleModifiers(keywordSyntax(), current, tp, c, keywordId());

void collect(current: (Type) `layout[<Type tp>]`, Collector c)
    = collectSyntaxRoleModifiers(layoutSyntax(), current, tp, c, layoutId());

@synopsis{Main worker for applying literal syntax role modifiers to any named type usage}
@benefits{
* `role` and `id` are expected (guaranteed by the call site) to align the SyntaxRole ADT with the IdRole ADT.
This way we don't have to convert between the two representations of the same concept.
}
private void collectSyntaxRoleModifiers(SyntaxRole role, Type current, tp:(Type) `<QualifiedName n>`, Collector c, IdRole id) {
    // We search with any data or syntax role, because the target role may not have been declared, and
    // here we do not know if we are checking a "source" or a "target" syntax role modifier (i.e. on the pattern match side, or
    // on the return type side). We only register the use of the name and do not compute the type of `tp` on its own
    // (as `collectNameInRoleContext` would), because the name may resolve to several roles, which only the modifier can disambiguate.
    useNameInAnyDataOrSyntaxRole(n, c);
    scope = c.getScope();

    // the wrapped name gets the same (modified) type as the modifier
    c.fact(tp, current);

    c.calculate("syntax role modification", current, [], AType(Solver s) {
        AType sel = selectModifiableType(role, s.getTypeInScope(tp, scope, dataOrSyntaxRoles));

        if (sel is aadt) {
            // reports missing type parameters, for example
            <msgs, result> = handleUserType(n, sel);
            for (FailMessage msg <- msgs) s.report(msg);
            return asyntaxRoleModifier(role, result);
        }
        else if (overloadedAType({<_, _, aadt(_,_,_)>, *_}) := sel) {
            <msgs, result> = handleUserType(n, sel);
            for (FailMessage msg <- msgs) s.report(msg);
            return result;
        }
        else if (sel is aparameter || sel is asyntaxRoleModifier) {
            return asyntaxRoleModifier(role, sel);
        }
        else {
            s.report(error(current, "Unable to modify the syntax role of `<tp>`; only type parameters like `&T`, and `data`, `syntax`, `lexical` or `keyword` types can be handled."));
            return sel;
        }
    });
}

private void collectSyntaxRoleModifiers(SyntaxRole role, Type current, tp:(Type) `&<Name n>`, Collector c, IdRole id) {
    c.use(n, {typeVarId()});
    scope = c.getScope();

    collect(tp, c);

    c.calculate("syntax role modification", current, [tp], AType(Solver s) {
        return asyntaxRoleModifier(role, s.getType(tp));
    });
}

// parameterized ADTs, like `data[List[int]]` or `data[List[&T]]`
private void collectSyntaxRoleModifiers(SyntaxRole role, Type current, tp:(Type) `<QualifiedName n>[<{Type ","}+ ts>]`, Collector c, IdRole id) {
    // see the non-parameterized case: the target role may not have been declared, so we search in all roles
    useNameInAnyDataOrSyntaxRole(n, c);
    scope = c.getScope();
    actuals = [t | t <- ts];
    collect(ts, c);
    requireSyntaxModifiableParameters(role, tp, c);

    // the wrapped type gets the same (modified) type as the modifier
    c.fact(tp, current);

    c.calculate("syntax role modification", current, actuals, AType(Solver s) {
        AType sel = selectModifiableType(role, s.getTypeInScope(n, scope, dataOrSyntaxRoles));

        if (sel is aadt) {
            // reports wrong numbers of type parameters, for example
            return asyntaxRoleModifier(role, handleParameterizedUserType(n, ts, sel, s));
        }
        else if (overloadedAType({<_, _, aadt(_,_,_)>, *_}) := sel) {
            <msgs, result> = handleUserType(n, sel);
            for (FailMessage msg <- msgs) s.report(msg);
            return result;
        }
        else {
            s.report(error(current, "Unable to handle the parameter kind in `<current>`; only parameterized abstract or concrete syntax types are understood here."));
            return sel;
        }
    });
}

@synopsis{Registers the use of a type name that is the argument of a syntax role modifier, in any data or syntax role}
private void useNameInAnyDataOrSyntaxRole(QualifiedName n, Collector c) {
    <qualifier, base> = splitQualifiedName(n);
    if (isEmpty(qualifier)) {
        c.use(n, dataOrSyntaxRoles);
    } else {
        c.useQualified([qualifier, base], n, dataOrSyntaxRoles, dataOrSyntaxRoles + {moduleId()});
    }
}

@synopsis{Selects, from all the types declared with the same name, the type that a syntax role modifier to `role` applies to}
@description{
* If the target role was declared, that definition is selected.
* Otherwise, if exactly one `data` or syntax definition exists, that one is selected and will be modified.
* Otherwise, if several of those exist, their `overloadedAType` is returned to report the ambiguity.
* Anything else, like aliases or type parameters, is returned unchanged.
}
private AType selectModifiableType(SyntaxRole role, AType par) {
    if (overloadedAType(overloads) := par) {
        // only the data and syntax definitions are candidates for modification; drop the rest (e.g. aliases)
        adts = {<l, r, a> | <l, r, AType a:aadt(_,_,_)> <- overloads};

        if ({<_, _, AType a:aadt(_,_, role)>, *_} := adts) {
            // we prefer the type with the target role
            return a;
        }
        else if ({<_, _, AType a>} := adts) {
            // the target is not declared, but there is a unique source to modify
            return a;
        }
        else if (size(adts) > 1) {
            // the target is not declared _and_ the sources are ambiguous;
            // e.g. if modified to `lexical[A]`, and `syntax A` and `data A` both exist at the same time
            return overloadedAType(adts);
        }
    }

    return par;
}

// nested modifiers, like `data[syntax[A]]`: the outermost role always applies,
private void collectSyntaxRoleModifiers(SyntaxRole role, Type current, tp:(Type) `<SyntaxRoleModifier m>`, Collector c, IdRole id) {
    collectSyntaxRoleModifiers(role, current, m.arg, c, id);
    c.fact(tp, current);

    // the inner modifier does not determine the resulting role, but it must still be well-formed:
    // `data[lexical[List[str]]]` is wrong because `str` can not be modified to a syntax type
    requireSyntaxModifiableParameters(syntaxRoleOf(m), m.arg, c);
}

private SyntaxRole syntaxRoleOf((SyntaxRoleModifier) `data[<Type _>]`)    = dataSyntax();
private SyntaxRole syntaxRoleOf((SyntaxRoleModifier) `syntax[<Type _>]`)  = contextFreeSyntax();
private SyntaxRole syntaxRoleOf((SyntaxRoleModifier) `lexical[<Type _>]`) = lexicalSyntax();
private SyntaxRole syntaxRoleOf((SyntaxRoleModifier) `keyword[<Type _>]`) = keywordSyntax();
private SyntaxRole syntaxRoleOf((SyntaxRoleModifier) `layout[<Type _>]`)  = layoutSyntax();

@synopsis{The actual type parameters of a (possibly modified) parameterized type}
private list[Type] actualTypeParameters((Type) `<QualifiedName _>[<{Type ","}+ ts>]`) = [t | t <- ts];
private list[Type] actualTypeParameters((Type) `<SyntaxRoleModifier m>`) = actualTypeParameters(m.arg);
private default list[Type] actualTypeParameters(Type _) = [];

@synopsis{The parameters of a parameterized type that is modified to a syntax role must be syntax types themselves}
@description{
This is checked on the actual type parameters, independently of the resolution of the name of the parameterized type.
}
private void requireSyntaxModifiableParameters(SyntaxRole role, Type tp, Collector c) {
    if (role == dataSyntax()) {
        return;
    }

    actuals = actualTypeParameters(tp);

    if (actuals == []) {
        return;
    }

    c.require("syntax modifiable parameters", tp, actuals, void (Solver s) {
        for (a <- actuals, AType p := s.getType(a), !isSyntaxModifiable(p)) {
            s.report(error(a, "`<prettyAType(p)>` can not be modified to a syntax type"));
        }
    });
}

private bool isSyntaxModifiable(aadt(_, _, SyntaxRole r))                = r != dataSyntax();
private bool isSyntaxModifiable(asyntaxRoleModifier(SyntaxRole r, _))    = r != dataSyntax();
private bool isSyntaxModifiable(aparameter(_, _))                        = true;
private default bool isSyntaxModifiable(AType _)                         = false;

// all other kinds of types are not supported (yet), but must not crash the checker
private default void collectSyntaxRoleModifiers(SyntaxRole _, Type current, Type tp, Collector c, IdRole _) {
    collect(tp, c);
    c.report(error(current, "Unsupported argument type `<tp>` for syntax role modifier; only type parameters like `&T`, abstract or concrete syntax names, and other syntax role modifiers are understood."));
}


@synopsis{A parsing function, useful for generating test cases.}
public Type parseType(str s) {
    return parse(#Type, s);
}
