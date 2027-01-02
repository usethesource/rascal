module lang::rascal::tests::concrete::Field

syntax C = "{" !<< B* bs;
syntax B = "b";

lexical N = [a-z]+ !>> [a-z];
syntax Asg = N var ":=" N with | "!" N record;

test bool stripLabels() {
  C ex2 = [C] "bbb";
  return B _ <- ex2.bs;
}

// Field names that are keywords in Java (and thus need escaping in generated code)

test bool javaKeywordFieldIsDefined() = ([Asg] "a:=b").var? && ([Asg] "a:=b").with? && !([Asg] "a:=b").record?;
test bool javaKeywordFieldHas() = ([Asg] "a:=b") has var && !(([Asg] "a:=b") has record);
test bool javaKeywordFieldAssign() { Asg x = [Asg] "a:=b"; x.with = [N] "c"; return "<x>" == "a:=c"; }
test bool javaKeywordFieldUpdate() = "<([Asg] "a:=b")[var = [N] "c"]>" == "c:=b";
