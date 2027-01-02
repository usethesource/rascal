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
@bootstrapParser
module lang::rascalcore::check::PathAnalysis

/*
    Perform a path analysis on the Rascal source code of a function.
    On the fly it will report dead code.
*/

extend lang::rascalcore::check::CheckerCommon;

import String;

/********************************************************************/
/*       Return path analysis                                       */
/********************************************************************/

bool returnsViaAllPath(FunctionBody fb, str fname, Collector c)
    = returnsViaAllPath([ statement | statement <- fb.statements ], fname, c);

bool returnsViaAllPath((Statement) `<Label label> <Visit vis>`, str fname,  Collector c){
   return  all(Case cs <- vis.cases, returnsViaAllPath(cs, fname, c)) && any(Case cs <- vis.cases, cs is \default)
           && !any(Case cs <- vis.cases, containsInsert(cs) || (cs is \default && mayFail(cs.statement)));
}

// Does a case contain an insert for its own visit? An insert ends the case, but the visit continues.
bool containsInsert(Case cs){
    top-down-break visit(cs){
        case (Statement) `insert <DataTarget _> <Statement _>`: return true;
        case Visit _: ; // skip nested visits
    }
    return false;
}

// May a statement fail as a whole? In the default of a visit this ends the default, but the visit continues.
// A fail in a loop, in the then part of an if, or in a case or catch with a pattern is handled by that construct itself.
bool mayFail((Statement) `fail ;`) = true;
bool mayFail((Statement) `<Label _> { <Statement+ statements> }`)
    = any(stat <- statements, mayFail(stat));
bool mayFail((Statement) `<Label _> if( <{Expression ","}+ _> ) <Statement _> else <Statement elseStatement>`)
    = mayFail(elseStatement);
bool mayFail((Statement) `<Label _> switch ( <Expression _> ) { <Case+ cases> }`)
    = any(cs <- cases, cs is \default, mayFail(cs.statement));
bool mayFail((Statement) `try <Statement body> <Catch+ handlers>`)
    = mayFail(body) || any(h <- handlers, h is \default, mayFail(h.body));
bool mayFail((Statement) `try <Statement body> <Catch+ handlers> finally <Statement finallyBody>`)
    = mayFail(body) || any(h <- handlers, h is \default, mayFail(h.body)) || mayFail(finallyBody);
default bool mayFail(Statement _) = false;

bool returnsViaAllPath((Statement) `<Label label> switch ( <Expression expression> ) { <Case+ cases> }`, str fname,  Collector c)
    = all(Case cs <- cases, returnsViaAllPath(cs, fname, c)) && any(Case cs <- cases, cs is \default);

bool returnsViaAllPath((Case) `case <PatternWithAction patternWithAction>`, str fname,  Collector c){
    return patternWithAction is arbitrary && returnsViaAllPath([patternWithAction.statement], fname, c);
}

bool returnsViaAllPath((Case) `default: <Statement statement>`, str fname,  Collector c)
    = returnsViaAllPath(statement, fname, c);

bool returnsViaAllPath((Statement) `try <Statement body> <Catch+ handlers>`, str fname,  Collector c)
    =  returnsViaAllPath(body, fname, c)
    && all(h <- handlers, returnsViaAllPath(h.body, fname, c));

bool returnsViaAllPath((Statement) `try <Statement body> <Catch+ handlers> finally <Statement finallyBody>`, str fname,  Collector c)
    =  returnsViaAllPath(body, fname, c) &&
       ( all(h <- handlers, returnsViaAllPath(h.body, fname, c))
       || returnsViaAllPath(finallyBody, fname, c)
       );


bool returnsViaAllPath((Statement) `<Label label> while( <{Expression ","}+ conditions> ) <Statement body>`, str fname,  Collector c){
    returnsViaAllPath(body, fname, c);
    return false;
}

bool returnsViaAllPath((Statement) `<Label label> do <Statement body> while ( <Expression condition> ) ;`, str fname,  Collector c){
    // A break (or a continue, unless the condition is always true) may reach the code after the loop
    jumps = jumpTargets(body, "<condition>" != "true");
    return returnsViaAllPath(body, fname, c)
           && "" notin jumps
           && !(label is \default && prettyPrintName(label.name) in jumps);
}

// The labels used by the break (and optionally continue) statements that jump out of a statement, "" for a jump without label.
// In a nested loop, a jump without label belongs to that nested loop.
set[str] jumpTargets(Statement stat, bool includeContinue){
    set[str] targets = {};
    top-down-break visit(stat){
        case (Statement) `break <Target target> ;`:
            targets += prettyPrintName("<target>");
        case (Statement) `continue <Target target> ;`:
            if(includeContinue) targets += prettyPrintName("<target>");
        case (Statement) `<Label _> while( <{Expression ","}+ _> ) <Statement body>`:
            targets += jumpTargets(body, includeContinue) - {""};
        case (Statement) `<Label _> do <Statement body> while ( <Expression _> ) ;`:
            targets += jumpTargets(body, includeContinue) - {""};
        case (Statement) `<Label _> for( <{Expression ","}+ _> ) <Statement body>`:
            targets += jumpTargets(body, includeContinue) - {""};
    }
    return targets;
}

bool returnsViaAllPath((Statement) `<Label label> for( <{Expression ","}+ generators> ) <Statement body>`, str fname,  Collector c){
    returnsViaAllPath(body, fname, c);
    return false;
}

bool returnsViaAllPath((Statement) `<Label label> if( <{Expression ","}+ conditions> ) <Statement thenStatement>`, str fname,  Collector c){
    returnsViaAllPath(thenStatement, fname,  c);
    return false;
}
bool returnsViaAllPath((Statement) `<Label label> if( <{Expression ","}+ conditions> ) <Statement thenStatement> else <Statement elseStatement>`, str fname,  Collector c)
    = returnsViaAllPath(thenStatement, fname, c) && returnsViaAllPath(elseStatement, fname, c);

bool returnsViaAllPath((Statement) `return <Statement statement>`, str fname,  Collector c) =
    (returnsViaAllPath(statement, fname, c) || true);

bool returnsViaAllPath((Statement) `return;`, str fname,  Collector c) =  true;

bool returnsViaAllPath((Statement) `throw <Statement statement>`, str fname,  Collector c) = true //returnsValue(statement,fname, c)
    when !(statement is emptyStatement);
bool returnsViaAllPath((Statement) `throw;`, str fname,  Collector c) = true;

bool returnsViaAllPath((Statement) `fail <Target target>;`, str fname,  Collector c) = isEmpty("<target>") || "<target>" == fname;
bool returnsViaAllPath((Statement) `filter;`, str fname,  Collector c) = true;
bool returnsViaAllPath((Statement) `insert <DataTarget dataTarget> <Statement statement>`, str fname,  Collector c) = true;

bool returnsViaAllPath((Statement) `<Label label> { <Statement+ statements> }`, str fname,  Collector c)
    = returnsViaAllPath([ statement | statement <- statements ], fname, c);

bool returnsViaAllPath((Statement) `{ <Statement+ statements> }`, str fname,  Collector c)
    = returnsViaAllPath([ statement | statement <- statements ], fname, c);

bool returnsViaAllPath(list[Statement] statements, str fname,  Collector c){
    int nstats = size(statements);
    if(nstats == 0){
        return false;
    }
    for(int i <- index(statements)){
        statement = statements[i];
        if(returnsViaAllPath(statement, fname, c)){
            reportDeadCode(statements[i+1 ..], c);
            return true;
        } else if(i == nstats - 1){
            return false;
        }
        if(leavesBlock(statement)){
            reportDeadCode(statements[i+1 ..], c);
            return false;
        }
    }
    return false;
}

default bool returnsViaAllPath(Statement s, str fname, Collector c) = false;

bool returnsValue((Statement) `<Assignable assignable> <Assignment operator> <Statement statement>`, str fname, Collector c)
    = returnsValue(statement, fname, c);
bool returnsValue((Statement) `<Label label> while( <{Expression ","}+ conditions> ) <Statement body>`, str fname, Collector c) = true;
bool returnsValue((Statement) `<Label label> do <Statement body> while ( <Expression condition> ) ;`, str fname, Collector c) = true;
bool returnsValue((Statement) `<Label label> for( <{Expression ","}+ generators> ) <Statement body>`, str fname, Collector c) = true;
bool returnsValue(stat:(Statement) `<Label label> switch ( <Expression expression> ) { <Case+ cases> }`, str fname,  Collector c) = returnsViaAllPath(stat, fname, c);
bool returnsValue(stat:(Statement) `<Label label> <Visit vis>`, str fname, Collector c) = returnsViaAllPath(stat, fname, c) || true;

bool returnsValue((Statement) `<Label label> { <Statement+ statements> }`,  str fname, Collector c)
    = returnsValue([stat | stat <- statements][-1], fname, c);

default bool returnsValue(Statement s,  str fname, Collector c) = s is expression || s is \visit || s is \assert || s is assertWithMessage
                                                                  || (s is \return && returnsValue(s.statement, fname, c));

bool leavesBlock((Statement) `fail <Target target> ;`) = true;
bool leavesBlock((Statement) `filter ;`) = true;
bool leavesBlock((Statement) `break <Target target> ;`) = true;
bool leavesBlock((Statement) `continue <Target target> ;`) = true;
bool leavesBlock((Statement) `insert <DataTarget dataTarget> <Statement statement>`) = true;
default bool leavesBlock(Statement s) = false;

void reportDeadCode(list[Statement] statements, Collector c){
    for(stat <- statements){
        if("<stat>" != ";") c.report(error(stat, "Dead code"));
    }
}
