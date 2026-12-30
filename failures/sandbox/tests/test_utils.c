#include <stdio.h>
#include "../src/utils.h"

int main(void) {
    if (add(2, 3) != 5) {
        printf("FAIL: add(2, 3) expected 5\n");
        return 1;
    }
    printf("PASS\n");
    return 0;
}
