/* What a machine's tables take beside its JIT region is counted before guest RAM is sized (Henge issue #11: 5120 MB free
   in one piece, 4096 MB asked for, and the tables of a 1 GB region took over 1 GB of it first). */
#include "machine.h"

#include <malloc/malloc.h>
#include <stdio.h>

static HvMachine m;
static int failures;
static void check(const char *what, int ok) {
    if (!ok) printf("FAIL: %s\n", what), failures++;
}

int main(void) {
    static const size_t sizes[] = {8u << 20, 256u << 20};
    for (int k = 0; k < 2; k++) {
        if (hv_machine_init(&m, sizes[k])) { printf("FAIL: no machine with a %zu MB region\n", sizes[k] >> 20); return 1; }
        uint64_t made = malloc_size(m.blocks) + malloc_size(m.slots) + malloc_size(m.slot_site) + malloc_size(m.slot_stub) +
                        malloc_size(m.slot_cond) + malloc_size(m.slot_xa) + malloc_size(m.slot_xpa) + malloc_size(m.slot_xnext);
        for (int i = 0; i < HV_MAX_CPUS; i++)
            made += malloc_size(m.percpu[i].ijc) + malloc_size(m.percpu[i].ucode) + malloc_size(m.percpu[i].cid_chunks);
        uint64_t counted = hv_machine_table_bytes(sizes[k]);
        printf("%zu MB region: tables counted %llu MB, made %llu MB\n", sizes[k] >> 20, (unsigned long long)(counted >> 20),
               (unsigned long long)(made >> 20));
        /* malloc rounds each up a little */
        check("the count is what a machine makes", made >= counted && made - counted < (uint64_t)32 << 20);
        hv_machine_free(&m);
    }
    uint64_t gb = hv_machine_table_bytes((size_t)1 << 30);
    printf("1024 MB region: %llu MB of tables\n", (unsigned long long)(gb >> 20));
    check("a 1 GB region's tables are more than the 512 MB kept back", gb > (uint64_t)512 << 20);
    check("the report's 4096 MB did not fit in 5120 MB beside them", (gb >> 20) + 4096 > 5120);
    uint64_t a = hv_machine_largest_ram_mb((size_t)1 << 30), b = hv_machine_largest_ram_mb((size_t)1 << 30);
    printf("room for guest RAM: %llu MB\n", (unsigned long long)a);
    check("there is room, in steps of 512 MB", a >= 1024 && a <= 16896 && a % 512 == 0);
    check("measuring gives everything back", a == b);
    check("tables that cannot fit leave no room", hv_machine_largest_ram_mb((size_t)1 << 39) == 0);
    puts(failures ? "machine tables: FAILED" : "machine tables: all pass");
    return failures != 0;
}
