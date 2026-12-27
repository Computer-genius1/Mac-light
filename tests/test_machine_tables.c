/* What a machine's tables take beside its JIT region is counted before guest RAM is sized (Henge issue #11: 5120 MB free
   in one piece, 4096 MB asked for, and the tables of a 1 GB region took over 1 GB of it first). */
#include "machine.h"

#include <malloc/malloc.h>
#include <stdio.h>
#include <sys/mman.h>

static HvMachine m;
static int failures;
static void check(const char *what, int ok) {
    if (!ok) printf("FAIL: %s\n", what), failures++;
}

static void *reserve(void *at, uint64_t bytes) {
    void *p = mmap(at, bytes, PROT_NONE, MAP_PRIVATE | MAP_ANON | (at ? MAP_FIXED : 0), -1, 0);
    return p == MAP_FAILED ? NULL : p;
}

/* As on an iPad without the extended addressing entitlement: all of the address space taken but one piece. */
static void short_of_space(void) {
    const uint64_t mb = 1 << 20;
    void *small = reserve(NULL, 1024 * mb), *report = reserve(NULL, 5120 * mb);
    if (!small || !report) { check("two pieces to give back", 0); return; }
    for (uint64_t size = (uint64_t)1 << 47; size >= 16 * mb; size /= 2)
        while (reserve(NULL, size)) {}
    munmap(small, 1024 * mb);
    uint64_t none = hv_machine_largest_ram_mb((size_t)1 << 30);
    reserve(small, 1024 * mb);
    munmap(report, 5120 * mb);
    uint64_t room = hv_machine_largest_ram_mb((size_t)1 << 30);
    void *whole = reserve(NULL, 5120 * mb);
    printf("1024 MB free: %llu MB for guest RAM; 5120 MB free: %llu MB\n", (unsigned long long)none, (unsigned long long)room);
    check("tables that do not fit leave no room", none == 0);
    check("5120 MB leaves an install its 2048 MB and 512 MB more", room >= 2560);
    check("and not the report's 4096 MB", room < 4096);
    check("measuring gave the piece back whole", whole != NULL);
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
    fflush(stdout);
    short_of_space(); /* last: nothing much can be mapped after it */
    puts(failures ? "machine tables: FAILED" : "machine tables: all pass");
    return failures != 0;
}
