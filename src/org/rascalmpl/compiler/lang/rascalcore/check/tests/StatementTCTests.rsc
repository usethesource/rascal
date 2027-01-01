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
module lang::rascalcore::check::tests::StatementTCTests
/*******************************************************************************
 * Copyright (c) 2009-2015 CWI
 * All rights reserved. This program and the accompanying materials
 * are made available under the terms of the Eclipse Public License v1.0
 * which accompanies this distribution, and is available at
 * http://www.eclipse.org/legal/epl-v10.html
 *
 * Contributors:

 *   * Jurgen J. Vinju - Jurgen.Vinju@cwi.nl - CWI
 *   * Paul Klint - Paul.Klint@cwi.nl - CWI
 *   * Bert Lisser - Bert.Lisser@cwi.nl - CWI
*******************************************************************************/

import lang::rascalcore::check::tests::StaticTestingUtils;

test bool assertOK1() = checkOK("assert true;");

test bool assertError2() = unexpectedType("assert 1;");

test bool assertOK2() = checkOK("assert true: \"msg\";");

test bool assertError3() = unexpectedType("assert 1: \"msg\";");

test bool assertError4() = unexpectedType("assert true: 5;");

test bool assertError5() = unexpectedType("assert 3.5;");

test bool assertError6() = unexpectedType("assert 3.5: \"Wrong expression type\";");

test bool assertError7() = undeclaredVariable("assert X;");
 
test bool assertError8() = undeclaredVariable("assert X: \"Wrong expression type\";");

test bool ifThenOK1() = checkOK("if(true) 1;");
test bool ifThenOK2() = checkOK("if(true,true) 1;");

test bool ifThenError1() = unexpectedType("if(true,\"a\") 1;");
test bool ifThenError2() = unexpectedType("if(3){n = 4;};");

test bool ifThenElseOK1() = checkOK("if(true) 1; else 2;");
test bool ifThenElseOK2() = checkOK("if(true,true) 1; else 2;");

test bool ifThenElseError1() = unexpectedType("if(true,\"a\") 1; else 2;");
test bool ifThenElseError2() = unexpectedType("if(\"abc\") {n = 4;} else {n=5;}");
  
test bool WhileOK1() = checkOK("void main(){ while(true) 1; }");
test bool WhileError1() = unexpectedType("void main(){ while(13) 1; }");

test bool solveError1() = unexpectedType("rel[int,int] R1 = {\<1,2\>, \<2,3\>, \<3,4\>}; rel[int,int] T = R1; solve (T; true)  T = T + (T o R1);");

test bool doWhileError1() = unexpectedType("do {n = 4;} while(3);");

test bool whileError1() = unexpectedType("while(3){n = 4;}");	

test bool doOK1() = checkOK("do 1; while(true);");
test bool doError1() = unexpectedType("do 1; while(13);");

// The code after a do statement can be reached via a break or continue in its body

test bool DoBreakNoDeadCode1() = checkModuleOK("
    module DoBreakNoDeadCode1
        int f(int n) { if(n \> 0) { do { if(n == 2) break; fail; } while(n \< 3); n += 10; } return n; }
    ");

test bool DoBreakNoDeadCode2() = checkModuleOK("
    module DoBreakNoDeadCode2
        int f(int n) { L: do { while(n \> 5) { break L; } return 1; } while(n \< 3); return n; }
    ");

test bool DoBreakNoDeadCode3() = checkModuleOK("
    module DoBreakNoDeadCode3
        int f(int n) { do { if(n == 2) break; return 1; } while(true); return n; }
    ");

test bool DoContinueNoDeadCode1() = checkModuleOK("
    module DoContinueNoDeadCode1
        int f(int n) { do { n += 1; if(n == 2) continue; return 1; } while(n \< 3); return n; }
    ");

test bool DoContinueNoDeadCode2() = checkModuleOK("
    module DoContinueNoDeadCode2
        int f(int n) { L: do { n += 1; for(i \<- [0..n]) { if(i == 2) continue L; } return 1; } while(n \< 3); return n; }
    ");

test bool DoContinueTrue() = checkModuleOK("
    module DoContinueTrue
        int f(int n) { do { n += 1; if(n == 2) continue; return 1; } while(true); }
    ");

test bool DoBreakMissingReturn() = checkModuleAndFilter("
    module DoBreakMissingReturn
        int f(int n) { do { if(n == 2) break; return 1; } while(n \< 3); }
    ", ["Missing return statement"]);

test bool DoContinueMissingReturn() = checkModuleAndFilter("
    module DoContinueMissingReturn
        int f(int n) { do { n += 1; if(n == 2) continue; return 1; } while(n \< 3); }
    ", ["Missing return statement"]);

test bool DoReturnDeadCode() = checkModuleAndFilter("
    module DoReturnDeadCode
        int f(int n) { do { return 1; } while(n \< 3); return n; }
    ", ["Dead code"]);

// The jump belongs to the nested loop or leaves an outer loop

test bool DoBreakDeadCode1() = checkModuleAndFilter("
    module DoBreakDeadCode1
        int f(int n) { do { while(n \> 5) { n -= 1; if(n == 7) break; else continue; } return 1; } while(n \< 3); return n; }
    ", ["Dead code"]);

test bool DoBreakDeadCode2() = checkModuleAndFilter("
    module DoBreakDeadCode2
        int f(int n) { L: do { do { if(n == 2) break L; return 1; } while(n \< 3); n += 1; } while(n \< 4); return n; }
    ", ["Dead code"]);

test bool DoContinueTrueDeadCode() = checkModuleAndFilter("
    module DoContinueTrueDeadCode
        int f(int n) { do { n += 1; if(n == 2) continue; return 1; } while(true); return n; }
    ", ["Dead code"]);

test bool forOK1() = checkOK("for(true) 1;");
test bool forError1() = unexpectedType("for(13) 1;");

test bool VisitOK1() = checkOK("visit(1) { case 1 =\> 2 } ");
test bool VisitError1() = unexpectedType("visit(1) { case 1 =\> \"a\" };");
test bool VisitOK2() = checkOK("visit(1) { case 1: insert 2; }");
test bool VisitError2() = unexpectedType("visit(1) { case 1: insert \"a\"; }");
test bool VisitError3() = unexpectedType("visit(1) { case int x: insert \"a\"; }");
test bool VisitError4() = unexpectedType("void main(){ visit(1) { case int x: insert 1; }; x; }");
test bool VisitError5() = unexpectedType("insert 2;");

// An insert ends the case, but not the enclosing function

test bool VisitInsertNoDeadCode1() = checkModuleOK("
    module VisitInsertNoDeadCode1
        int f(value v) { visit(v) { case int _: insert 3; default: return 2; } return 4; }
    ");

test bool VisitInsertNoDeadCode2() = checkModuleOK("
    module VisitInsertNoDeadCode2
        int f(value v) { visit(v) { case int i: if(i \> 1) insert 3; else return 1; default: return 2; } return 4; }
    ");

test bool VisitInsertMissingReturn() = unexpectedTypeInModule("
    module VisitInsertMissingReturn
        int f(value v) { g = int() { visit(v) { case int _: insert 3; default: return 2; } }; return g(); }
    ");

test bool VisitInsertDeadCode1() = checkModuleAndFilter("
    module VisitInsertDeadCode1
        int f(value v) { n = 0; visit(v) { case int _: { insert 3; n += 1; } } return n; }
    ", ["Dead code"]);

test bool VisitInsertDeadCode2() = checkModuleAndFilter("
    module VisitInsertDeadCode2
        int f(value v) { n = 0; visit(v) { case int i: { if(i \> 1) insert 3; else insert 4; n += 1; } } return n; }
    ", ["Dead code"]);

// The insert belongs to the nested visit

test bool VisitInsertDeadCode3() = checkModuleAndFilter("
    module VisitInsertDeadCode3
        int f(value v) { visit(v) { case int i: { visit([i]) { case int j: insert j + 1; } return 3; } default: return 2; } return 5; }
    ", ["Dead code"]);

test bool VisitReturnDeadCode() = checkModuleAndFilter("
    module VisitReturnDeadCode
        int f(value v) { visit(v) { case int _: return 3; default: return 2; } return 4; }
    ", ["Dead code"]);

// A fail in the default of a visit ends the default, but not the enclosing function

test bool VisitDefaultFailNoDeadCode1() = checkModuleOK("
    module VisitDefaultFailNoDeadCode1
        int f(value v) { visit(v) { case int _: return 1; default: fail; } return 3; }
    ");

test bool VisitDefaultFailNoDeadCode2() = checkModuleOK("
    module VisitDefaultFailNoDeadCode2
        int f(value v) { visit(v) { case int _: return 1; default: if(str _ := v) return 2; else fail; } return 3; }
    ");

test bool VisitDefaultFailMissingReturn() = unexpectedTypeInModule("
    module VisitDefaultFailMissingReturn
        int f(value v) { g = int() { visit(v) { case int _: return 1; default: fail; } }; return g(); }
    ");

test bool VisitDefaultFailDeadCode1() = checkModuleAndFilter("
    module VisitDefaultFailDeadCode1
        int f(value v) { n = 0; visit(v) { case int _: return 1; default: { fail; n += 1; } } return n; }
    ", ["Dead code"]);

// The fail is handled by the if or by the case

test bool VisitDefaultFailDeadCode2() = checkModuleAndFilter("
    module VisitDefaultFailDeadCode2
        int f(value v) { visit(v) { case int _: return 1; default: { if(str _ := v) fail; return 2; } } return 3; }
    ", ["Dead code"]);

test bool VisitCaseFailDeadCode() = checkModuleAndFilter("
    module VisitCaseFailDeadCode
        int f(value v) { visit(v) { case int _: fail; default: return 2; } return 3; }
    ", ["Dead code"]);

test bool WrongInsert() = unexpectedType("String vs = visit ([1,2,3]) {case 1: insert \"abc\";} == [\"abc\", 2, 3];;");

// https://github.com/cwi-swat/rascal/issues/416

test bool Issue416() = checkModuleOK(
    "module Issue416
    '   data D = d(int i) | d();
    '   D d(int i) { if (i % 2 == 0) fail d; else return d();}");

// https://github.com/cwi-swat/rascal/issues/432

test bool Issue432() = unexpectedType("set[value] s := {} && s\<0\> == {};"); 

test bool IfConditions() = checkModuleOK("
    module IfConditions

    data RuntimeException
        = PathNotFound(loc location)
        | PathNotFound(set[loc] locs);

    bool exists(loc f);

    public loc find(str name, list[loc] path) throws PathNotFound {
        if (dir \<- path, f := dir + \"/\<name\>\", exists(f)) {
            return f;
        }
        throw PathNotFound({dir + \"/\<name\>\" | dir \<- path});
    }
");
