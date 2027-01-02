module lang::rascal::tests::extends1::BaseVariable

int counter = 0;
list[int] elems = [];

int getCounter() = counter;

int nextCounter() {
    counter += 1;
    return counter;
}
