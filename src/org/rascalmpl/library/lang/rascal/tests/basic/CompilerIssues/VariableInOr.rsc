module lang::rascal::tests::basic::CompilerIssues::VariableInOr

data D = d1(int n) | label(D d);

int f(D d) = e.n
    when label(D e) := d || e := d;
    
test bool testF() = f(label(d1(10))) == 10;