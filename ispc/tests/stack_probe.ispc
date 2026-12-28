extern "C" void fill_stack(uniform int values[], uniform int count);

#define STACK_COUNT 65536

export uniform int check_stack() {
    // Escape the array so optimization cannot eliminate the guarded stack use.
    uniform int values[STACK_COUNT];
    fill_stack(values, STACK_COUNT);
    return values[STACK_COUNT - 1];
}
