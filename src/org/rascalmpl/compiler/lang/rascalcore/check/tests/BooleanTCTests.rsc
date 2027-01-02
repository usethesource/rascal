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
module lang::rascalcore::check::tests::BooleanTCTests

import lang::rascalcore::check::tests::StaticTestingUtils;

test bool OrOK1() = checkOK("set[int] f(list[int] ns) = { n | x \<- ns, n := 3 || n := 4};");
test bool OrOK2() = checkOK("set[int] f(list[int] ns) = { n | x \<- ns, int n := 3 || n := 4};");
test bool OrOK3() = checkOK("set[int] f(list[int] ns) = { n | x \<- ns, n := 3 || int n := 4};");
test bool OrOK4() = checkOK("set[int] f(list[int] ns) = { n | x \<- ns, int n := 3 || int n := 4};");
test bool OrOK5() = checkOK("set[int] f(list[int] ns) = { n | x \<- ns, int n := 3 || int n := 4 || int n := 5};");
test bool OrOK6() = checkOK("set[int] f(list[int] ns) = { n | x \<- ns, n := 3 || (n := 4 || n := 5)};");
test bool OrOK7() = checkOK("set[int] f(list[int] ns) = { n | x \<- ns, [*int _, int n] := ns || ((int n := 4 || int n := 5) && n \> 4)};");

test bool OrNOTOK1() = undeclaredVariable("set[int] f(list[int] ns) = { n | x \<- ns, n := 3 || m := 4};");
test bool OrNOTOK2() = undeclaredVariable("set[int] f(list[int] ns) = { n | x \<- ns, int n := 3 || m := 4};");
test bool OrNOTOK3() = undeclaredVariable("set[int] f(list[int] ns) = { n | x \<- ns, n := 3 || int m := 4};");
test bool OrNOTOK4() = undeclaredVariable("set[int] f(list[int] ns) = { n | x \<- ns, int n := 3 || int m := 4};");
test bool OrNOTOK5() = undeclaredVariable("set[int] f(list[int] ns) = { n | x \<- ns, int n := 3 || int n := 4 || int m := 5};");

// typed variables should have the same type in all alternatives
test bool OrTypedOK1() = checkOK("bool f(value v) = (list[int] n := v || [*int n] := v) && n == [2];");
test bool OrTypedOK2() = checkOK("bool f(value v) = ([*int n] := v || [*int n, 3] := v) && n == [2];");
test bool OrTypedOK3() = checkOK("bool f(value v) = (int n : 3 := v || int n : 4 := v || \<int n, 1\> := v) && n \> 2;");
test bool OrTypedOK4() = checkOK("bool f(value v) = (int _ := v || real _ := v);");
test bool OrTypedOK5() = checkOK("bool f(value v) = ([*int _] := v || {*str _} := v || int _ : 3 := v);");

test bool OrTypedNOTOK1() = unexpectedType("bool f(value v) = (int n := v || real n := v) && n \> 2;");
test bool OrTypedNOTOK2() = unexpectedType("bool f(value v) = (int n := v || num n := v) && n \> 2;");
test bool OrTypedNOTOK3() = unexpectedType("bool f(value v) = (num n := v || int n := v) && n \> 2;");
test bool OrTypedNOTOK4() = unexpectedType("bool f(value v) = (int n := v || int n := v || \<real n, 1\> := v) && n \> 2;");
test bool OrTypedNOTOK5() = unexpectedType("bool f(value v) = (n := 1 || real n := v) && n \> 2;");
test bool OrTypedNOTOK6() = unexpectedType("bool f(value v) = ([*int n] := v || [*str n] := v) && n == [];");
test bool OrTypedNOTOK7() = unexpectedType("bool f(value v) = ([*int n] := v || {*int n} := v) && n == [];");
test bool OrTypedNOTOK8() = unexpectedType("bool f(value v) = (int n : 3 := v || str n : \"a\" := v) && n == 3;");

test bool OrOK5() = checkModuleOK("
    module OrOK5
        data D = d1(int n) | d2(int n, int m);
        set[int] f(list[D] ds) = { n | d \<- ds, d1(n) := d || d2(n, _) := d };
    ");
                            
test bool OrOK6() = checkModuleOK("
    module OrOK6
        data D = d1(int n) | d2(int n, int m);  
        set[int] f(list[D] ds) = { n | d \<- ds, d1(int n) := d || d2(n, _) := d };
    ");
                                                     
test bool OrOK7() = checkModuleOK("
    module OrOK7
        data D = d1(int n) | d2(int n, int m);
        set[int] f(list[D] ds) = { n | d \<- ds, d1(n) := d || d2(int n, _) := d };
    ");
                           
test bool OrOK8() = checkModuleOK("
    module OrOK8
        data D = d1(int n) | d2(int n, int m);
        set[int] f(list[D] ds) = { n | d \<- ds, d1(int n) := d || d2(int n, _) := d };
    ");
                                
test bool OrNOTOK5() = undeclaredVariableInModule("
    module OrNOTOK5
        data D = d1(int n) | d2(int n, int m);
        set[int] f(list[D] ds) = { n | d \<- ds, d1(n) := d || d2(m, _) := d };
    ");
                            
test bool OrNOTOK6() = undeclaredVariableInModule("
    module OrNOTOK6
        data D = d1(int n) | d2(int n, int m);
        set[int] f(list[D] ds) = { n | d \<- ds, d1(int n) := d || d2(m, _) := d };
    ");
                                                    
test bool OrNOTOK7() = undeclaredVariableInModule("
    module OrNOTOK7
        data D = d1(int n) | d2(int n, int m);
        set[int] f(list[D] ds) = { n | d \<- ds, d1(n) := d || d2(int m, _) := d };
    ");
                           
test bool OrNOTOK8() = undeclaredVariableInModule("
    module OrNOTOK8
        data D = d1(int n) | d2(int n, int m);
        set[int] f(list[D] ds) = { n | d \<- ds, d1(int n) := d || d2(int m, _) := d };
    ");
                          
                        