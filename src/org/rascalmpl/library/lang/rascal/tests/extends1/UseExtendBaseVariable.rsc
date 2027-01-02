module lang::rascal::tests::extends1::UseExtendBaseVariable

// Assign to variables that are declared in an extended module

extend lang::rascal::tests::extends1::BaseVariable;

test bool assignVariable() {
    counter = 5;
    return counter == 5 && getCounter() == 5;
}

test bool assignVariableAfterUpdate() {
    nextCounter();
    counter = 0;
    return nextCounter() == 1 && counter == 1;
}

test bool assignVariableWithOperator() {
    counter = 1;
    counter += 2;
    return getCounter() == 3;
}

test bool assignVariableInClosure() {
    counter = 1;
    void() inc = void() { counter += 1; };
    inc();
    return getCounter() == 2;
}

test bool assignVariableInVisit() {
    counter = 0;
    visit([1, 2, 3]) { case int n: counter += n; }
    return getCounter() == 6;
}

test bool assignVariableSubscript() {
    elems = [1, 2, 3];
    elems[1] = 20;
    return elems == [1, 20, 3];
}
