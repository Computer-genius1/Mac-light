/* Surfaces whose rows the GPU cannot view (Henge issue #252: 65x51 BGRA on rows of 272 bytes drew as magenta
   boxes on an M2 iPad). Runs the graphics replay itself, with hand-built commands and a stand-in for guest
   memory, on the host's GPU: what the guest's CPU wrote must reach the GPU, and what the GPU drew must reach
   the guest's memory, in the order of the commands, without touching the bytes between rows.

   It acts like a GPU that needs 64-byte rows, whatever this one needs. HV_PVG_LINEAR_ALIGN=0 tests this GPU as it is. */
#include "../devices/pvg_metal.m"

#include <unistd.h>

#define PAGE 0x4000u
#define RAM_SIZE (128u * PAGE)
static uint8_t *ram; /* the guest's memory; the task's addresses are the same as the physical ones */
static uint8_t descriptors[4][1024];

/* The part of the graphics device the replay calls. */
int hv_pvg_trace_on(void) { return 0; }
int hv_pvg_lite_old_driver(HvPvgLite *p) { (void)p; return 0; }
void hv_pvg_lite_command(HvPvgLite *p, const uint32_t *c, uint32_t n) { (void)p, (void)c, (void)n; }
void hv_pvg_lite_complete(HvPvgLite *p, uint32_t ch, uint32_t stamp) { (void)p, (void)ch, (void)stamp; }
uint8_t *hv_pvg_lite_display_page(HvPvgLite *p) { (void)p; return NULL; }
int hv_metallib_relabel(uint8_t *buf, size_t len, int stage, const char **why) { (void)buf, (void)len, (void)stage, (void)why; return 0; }
void *hv_pvg_lite_phys(HvPvgLite *p, uint64_t pa, uint64_t n) { (void)p; return pa + n <= RAM_SIZE ? ram + pa : NULL; }
uint8_t *hv_pvg_lite_page(HvPvgLite *p, uint32_t page) { return hv_pvg_lite_phys(p, (uint64_t)page * PAGE, PAGE); }
int hv_pvg_lite_task_read(HvPvgLite *p, uint32_t task, uint64_t at, void *to, uint32_t n) {
    (void)task;
    const void *from = hv_pvg_lite_phys(p, at, n);
    if (!from) return -1;
    memcpy(to, from, n);
    return 0;
}
void hv_pvg_lite_task_pages(HvPvgLite *p, uint32_t task, uint64_t first, uint64_t n, uint32_t *out) {
    (void)p, (void)task;
    for (uint64_t i = 0; i < n; i++) out[i] = (uint32_t)(first + i);
}
#define OBJECTS (1 * PAGE) /* the task's object list */
uint64_t hv_pvg_lite_task_objects(HvPvgLite *p, uint32_t task) { (void)p, (void)task; return OBJECTS; }
const uint8_t *hv_pvg_lite_surface(HvPvgLite *p, uint32_t id) { (void)p; return id && id < 4 ? descriptors[id] : NULL; }

/* Guest memory: records, commands, then the surfaces and one buffer. */
#define RECORDS (2 * PAGE)
#define COMMANDS (4 * PAGE)
#define PAGE_LISTS (6 * PAGE)
#define SURFACE(id) ((8 + 16 * (id)) * PAGE)
#define BUFFER (100 * PAGE)
enum { TEX_A = 1, TEX_A_AGAIN, VIEW_A, TEX_B, BUF, KERNEL };

static void put32(uint32_t at, uint32_t v) { memcpy(ram + at, &v, 4); }
static void put64(uint32_t at, uint64_t v) { memcpy(ram + at, &v, 8); }

static void object_entry(uint32_t ref, uint32_t type, uint32_t size) {
    put32(OBJECTS + ref * 12, type | size << 8);
    put64(OBJECTS + ref * 12 + 4, RECORDS + ref * 256);
}

static void surface_entry(uint32_t id, uint32_t w, uint32_t h, uint32_t row) {
    uint8_t *d = descriptors[id];
    uint64_t alloc = ((uint64_t)row * h + PAGE - 1) & ~(uint64_t)(PAGE - 1), w64 = w, h64 = h, row64 = row;
    uint32_t list = PAGE_LISTS + id * 0x2000;
    uint32_t named = list >> 12 | 1, fourcc = 'BGRA';
    memset(d, 0, 1024);
    memcpy(d, &named, 4), memcpy(d + 4, &fourcc, 4), memcpy(d + 0x18, &alloc, 8);
    memcpy(d + 0x20, &w64, 8), memcpy(d + 0x28, &h64, 8), memcpy(d + 0x30, &row64, 8);
    for (uint32_t i = 0; i < alloc / PAGE; i++) put32(list + i * 4, (SURFACE(id) + i * PAGE) >> 12 | 1);
}

static void mapped_texture(uint32_t ref, uint32_t id, uint32_t w, uint32_t h, MTLTextureUsage usage) {
    uint32_t at = RECORDS + ref * 256;
    put64(at, id), put32(at + 8, 0x16), put32(at + 12, 32), put32(at + 16, ref);
    uint8_t *d = ram + at + 20;
    uint16_t format = MTLPixelFormatBGRA8Unorm, one = 1;
    d[0] = MTLTextureType2D, d[1] = (uint8_t)usage;
    memcpy(d + 2, &format, 2);
    put32(at + 24, w), put32(at + 28, h), put32(at + 32, 1);
    memcpy(d + 16, &one, 2), memcpy(d + 18, &one, 2), memcpy(d + 20, &one, 2);
    object_entry(ref, OBJ_MAPPED_TEXTURE, 84);
}

/* One batch being written: segments of {size, encoder type}, each with {tag, size, data} records. */
static uint32_t segments[8][2], nsegments, end_at;
static void segment(uint32_t type) {
    segments[nsegments][0] = end_at;
    segments[nsegments++][1] = 8;
    put32(end_at, 0), put32(end_at + 4, type);
    end_at += 8;
}
static uint32_t record(uint32_t tag, uint32_t size) { /* where its data goes, cleared */
    uint32_t *s = segments[nsegments - 1], at = end_at + 8;
    put32(end_at, tag), put32(end_at + 4, size + 8);
    memset(ram + at, 0, size);
    end_at += size + 8, s[1] += size + 8;
    put32(s[0], s[1] - 8);
    return at;
}

static int failures;
static void run(HvReplay *r, const char *what) {
    uint32_t args[3 + 8 * 4] = {0, 0, nsegments};
    for (uint32_t i = 0; i < nsegments; i++) args[3 + i * 4] = segments[i][0], args[5 + i * 4] = segments[i][1];
    [r exec:args length:12 + nsegments * 16 channel:0 stamp:0];
    [r->last_cb waitUntilCompleted];
    dispatch_group_wait(r->completions, DISPATCH_TIME_FOREVER);
    if (r->failed || r->last_cb.error) printf("FAIL: %s: the GPU's work failed\n", what), failures++, r->failed = 0;
    nsegments = 0, end_at = COMMANDS;
}

static void to_buffer(uint32_t texture, uint32_t w, uint32_t h) { /* rows of 1024 bytes */
    segment(2);
    uint32_t d = record(302, 0x58);
    put32(d, texture), put32(d + 4, BUF);
    put64(d + 0x20, w), put64(d + 0x28, h), put64(d + 0x30, 1), put64(d + 0x40, 1024);
}

static void clear(uint32_t texture, double b, double g, double red, double a) {
    segment(0);
    uint32_t d = record(26, 0x4c + 8 * 0x3c), c = d + 0x4c;
    double colour[4] = {red, g, b, a};
    uint16_t load = MTLLoadActionClear, store = MTLStoreActionStore;
    put32(c, texture);
    memcpy(ram + c + 20, &load, 2), memcpy(ram + c + 22, &store, 2), memcpy(ram + c + 0x1c, colour, sizeof colour);
}

static uint32_t pattern(uint32_t x, uint32_t y, uint32_t seed) { return 0xff000000u | (x * 3 + seed) % 256 | (y * 5 % 256) << 8 | ((x ^ y) & 0xff) << 16; }

static void fill(uint32_t id, uint32_t w, uint32_t h, uint32_t row, uint32_t seed) {
    memset(ram + SURFACE(id), 0xab, row * h);
    for (uint32_t y = 0; y < h; y++)
        for (uint32_t x = 0; x < w; x++) put32(SURFACE(id) + y * row + x * 4, pattern(x, y, seed));
}

/* Every pixel is the pattern (or the one colour), and with padded, the bytes after each row are as they were. */
static void check(const char *what, uint32_t at, uint32_t w, uint32_t h, uint32_t row, BOOL one, uint32_t value, BOOL padded) {
    unsigned wrong = 0, spilled = 0;
    uint32_t first = 0;
    for (uint32_t y = 0; y < h; y++) {
        for (uint32_t x = 0; x < w; x++) {
            uint32_t v;
            memcpy(&v, ram + at + y * row + x * 4, 4);
            if (v != (one ? value : pattern(x, y, value)) && !wrong++) first = v;
        }
        for (uint32_t i = w * 4; padded && i < row; i++) spilled += ram[at + y * row + i] != 0xab;
    }
    if (wrong || spilled) printf("FAIL: %ux%u row %u: %s: %u wrong pixels (first %08x), %u bytes changed between rows\n", w, h, row, what, wrong, first, spilled), failures++;
}

static void size_case(id<MTLDevice> device, id<MTLComputePipelineState> kernel, uint32_t w, uint32_t h, uint32_t row, BOOL copies) {
    memset(ram, 0, RAM_SIZE);
    nsegments = 0, end_at = COMMANDS;
    surface_entry(1, w, h, row), surface_entry(2, w, h, row);
    mapped_texture(TEX_A, 1, w, h, MTLTextureUsageShaderRead);
    mapped_texture(TEX_A_AGAIN, 1, w, h, MTLTextureUsageShaderRead);
    mapped_texture(TEX_B, 2, w, h, MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite);
    uint32_t v = RECORDS + VIEW_A * 256;
    put32(v, 7), put32(v + 4, 2), put32(v + 8, VIEW_A), put32(v + 12, TEX_A), put32(v + 16, MTLPixelFormatRGBA8Unorm);
    object_entry(VIEW_A, OBJ_LINEAR_TEXTURE, 18);
    put64(RECORDS + BUF * 256, 16 * PAGE), put32(RECORDS + BUF * 256 + 8, BUFFER / PAGE);
    object_entry(BUF, OBJ_BUFFER, 16);
    object_entry(KERNEL, OBJ_SERIALIZED, 0);

    HvReplay *r = [HvReplay new];
    r->device = device;
    r->queue = [device newCommandQueue];
    r->completions = dispatch_group_create();
    r->tasks = [NSMutableDictionary new];
    r->surfaces = [NSMutableDictionary new];
    r->mapped_textures = [NSMutableDictionary new];
    r->complaints = [NSMutableSet new];
    HvObject *k = [HvObject new];
    memcpy(k->entry, ram + OBJECTS + KERNEL * 12, 12);
    k->object = kernel;
    r->tasks[@0] = [@{@(KERNEL): k} mutableCopy];

    fill(1, w, h, row, 7);
    HvObject *a = [r object:TEX_A task:0];
    if (!a || !a->object || (copies && !a->linear_row)) {
        printf("FAIL: %ux%u row %u: %s\n", w, h, row, a && a->object ? "not a copy" : "no texture"), failures++;
        return;
    }

    to_buffer(TEX_A, w, h);
    run(r, "reading");
    check("the CPU's pixels, read by the GPU", BUFFER, w, h, 1024, NO, 7, NO);

    fill(1, w, h, row, 90); /* the same texture again, after the CPU drew something else */
    to_buffer(TEX_A, w, h);
    run(r, "reading again");
    check("the CPU's new pixels", BUFFER, w, h, 1024, NO, 90, NO);

    /* A shader reading one surface and writing another. */
    fill(2, w, h, row, 200);
    segment(1);
    put32(record(208, 4), KERNEL);
    uint32_t d = record(206, 16);
    put32(d + 4, 2), put32(d + 8, TEX_A), put32(d + 12, TEX_B);
    d = record(202, 48);
    put64(d, w), put64(d + 8, h), put64(d + 16, 1), put64(d + 24, 8), put64(d + 32, 8), put64(d + 40, 1);
    run(r, "compute");
    check("a shader's copy, in guest memory", SURFACE(2), w, h, row, NO, 90, YES);

    /* A render pass, and in the same batch a read through another texture over the same surface (another process's). */
    clear(TEX_A, 1, 0, 0, 1);
    to_buffer(TEX_A_AGAIN, w, h);
    run(r, "render");
    check("a render pass, in guest memory", SURFACE(1), w, h, row, YES, 0xff0000ff, YES);
    check("a render pass, read through another texture", BUFFER, w, h, 1024, YES, 0xff0000ff, NO);

    /* Through a view in another format: its red is the surface's blue. */
    clear(VIEW_A, 0, 1, 1, 1);
    run(r, "render to a view");
    check("a render pass into a view, in guest memory", SURFACE(1), w, h, row, YES, 0xff00ffff, YES);
}

int main(void) {
    @autoreleasepool {
        alarm(60);
        setenv("HV_PVG_LINEAR_ALIGN", "64", 0);
        BOOL forced = atoi(getenv("HV_PVG_LINEAR_ALIGN")) >= 64;
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        if (!device || posix_memalign((void **)&ram, PAGE, RAM_SIZE)) { printf("FAIL: no Metal device or memory\n"); return 1; }
        printf("%s: BGRA rows on %lu bytes, tested as %lu\n", device.name.UTF8String,
               (unsigned long)[device minimumLinearTextureAlignmentForPixelFormat:MTLPixelFormatBGRA8Unorm],
               (unsigned long)linear_alignment(device, MTLPixelFormatBGRA8Unorm));
        NSError *err = nil;
        id<MTLLibrary> lib = [device newLibraryWithSource:@"#include <metal_stdlib>\nusing namespace metal;\n"
            "kernel void k(texture2d<float> a [[texture(0)]], texture2d<float, access::write> b [[texture(1)]], uint2 p [[thread_position_in_grid]]) {"
            " b.write(a.read(p), p); }" options:nil error:&err];
        id<MTLFunction> f = [lib newFunctionWithName:@"k"];
        id<MTLComputePipelineState> kernel = f ? [device newComputePipelineStateWithFunction:f error:&err] : nil;
        if (!kernel) { printf("FAIL: no kernel: %s\n", err.localizedDescription.UTF8String); return 1; }
        size_case(device, kernel, 65, 51, 272, forced);
        size_case(device, kernel, 130, 101, 528, forced);
        size_case(device, kernel, 130, 101, 544, forced);
        size_case(device, kernel, 128, 64, 512, NO); /* and one that every GPU can view */
        puts(failures ? "small surfaces: FAILED" : "small surfaces: all pass");
        return failures != 0;
    }
}
