// NexusOffsetDump.m v4 — Dylib dump offset: panel 3 tab + lg live + xuất dump.cs.
//
// Inject vào app bất kỳ (LC_LOAD_DYLIB). Mở app -> hiện panel -> tự chạy
// dump, lg chạy live trong panel -> xong tự xuất file ra Documents:
//   - dump.cs          (il2cpp, kiểu Il2CppDumper: namespace -> class ->
//                       field offset + method RVA)
//   - NexusOffsets.txt  (image/framework, ObjC theo image, Mach-O symbols,
//                       metadata global-metadata.dat)
//   - global-metadata.dat + UnityFramework (file gốc cho Il2CppDumper)
//
// Panel 3 tab: Dump (lg + tiến trình) | Cài đặt (toggle từng phần,
// Full offset, kích thước panel) | About (tác giả + info app).
// Xoay ngang/dọc tự dựng lại panel. Chạy trên mọi app (không hardcode bundle).
//
// Không hook, không sửa gì trong app — chỉ đọc runtime.
// Nút nổi logo Z (kéo thả) để mở/đóng panel. Panel kéo được bằng thanh tiêu đề.
// Chạm vùng trống panel không ảnh hưởng app (cửa sổ pass-through).
//
// Build: xcrun -sdk iphoneos clang -arch arm64 -dynamiclib -fobjc-arc
//        -isysroot $(xcrun --sdk iphoneos --show-sdk-path)
//        -miphoneos-version-min=14.0 -framework Foundation -framework UIKit
//        -framework CoreGraphics -framework QuartzCore
//        -o NexusOffsetDump.dylib NexusOffsetDump.m

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <mach-o/nlist.h>
#import <mach/mach.h>
#import <dlfcn.h>
#import <stdio.h>
#import <stdlib.h>
#import <stdarg.h>
#import <string.h>
#import <sys/sysctl.h>
#import <unistd.h>

// --- String obfuscation: cac dinh danh nhay cam luu duoi dang XOR, giai ma luc chay ---
static char g_dB[256];
static const char *zChr(const unsigned char *enc, size_t len) {
    if (len >= sizeof(g_dB)) return "";
    for (size_t i = 0; i < len; i++) g_dB[i] = (char)(enc[i] ^ 0x5A ^ (unsigned char)(i & 0x07));
    g_dB[len] = 0;
    return g_dB;
}
static NSString *zStr(const unsigned char *enc, size_t len) {
    return [NSString stringWithUTF8String:zChr(enc, len)];
}
static BOOL zDA(void) {
    int mib[4] = {1, 14, 1, getpid()}; // {CTL_KERN, KERN_INFO, KERN_INFO_PROC, pid} (so, SDK iOS khong khai bao ten)
    struct kinfo_proc info;
    size_t size = sizeof(info);
    memset(&info, 0, sizeof(info));
    if (sysctl(mib, 4, &info, &size, NULL, 0) != 0) return NO;
    return (info.kp_proc.p_flag & 0x00000800) != 0; // P_TRACED
}
static const unsigned char kS00[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x39, 0x35, 0x36, 0x39, 0x30, 0x30, 0x00, 0x3b, 0x38, 0x2e};
static const unsigned char kS01[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x39, 0x35, 0x36, 0x39, 0x30, 0x30, 0x00, 0x3b, 0x38, 0x2e, 0x04, 0x39, 0x2a, 0x2d, 0x3a, 0x31, 0x3f, 0x36, 0x32, 0x3d, 0x2a};
static const unsigned char kS02[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x3c, 0x29, 0x28, 0x3d, 0x34, 0x3c, 0x33, 0x25, 0x02, 0x3d, 0x3e, 0x2c, 0x06, 0x37, 0x32, 0x3d, 0x3a, 0x3f};
static const unsigned char kS03[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x34, 0x37, 0x3a, 0x3f, 0x3c, 0x01, 0x38, 0x39, 0x29, 0x05, 0x35, 0x39, 0x34, 0x3b};
static const unsigned char kS04[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x34, 0x37, 0x3a, 0x3f, 0x3c, 0x01, 0x38, 0x39, 0x29, 0x05, 0x38, 0x34, 0x38, 0x2d, 0x2c, 0x03, 0x3e, 0x35, 0x2e, 0x36, 0x2d};
static const unsigned char kS05[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x34, 0x37, 0x3a, 0x3f, 0x3c, 0x01, 0x38, 0x39, 0x29, 0x05, 0x38, 0x34, 0x38, 0x2d, 0x2c};
static const unsigned char kS06[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x3e, 0x36, 0x3a, 0x2b, 0x2a, 0x01, 0x38, 0x39, 0x29, 0x05, 0x36, 0x3d, 0x2d, 0x36, 0x30, 0x38, 0x2e};
static const unsigned char kS07[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x3e, 0x36, 0x3a, 0x2b, 0x2a, 0x01, 0x38, 0x39, 0x29, 0x05, 0x3d, 0x31, 0x3c, 0x32, 0x3b, 0x2f};
static const unsigned char kS08[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x3e, 0x36, 0x3a, 0x2b, 0x2a, 0x01, 0x38, 0x39, 0x29, 0x05, 0x35, 0x39, 0x34, 0x3b};
static const unsigned char kS09[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x3e, 0x36, 0x3a, 0x2b, 0x2a, 0x01, 0x38, 0x39, 0x29, 0x05, 0x35, 0x39, 0x34, 0x3b, 0x2c, 0x2c, 0x3c, 0x39, 0x3e};
static const unsigned char kS10[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x30, 0x3f, 0x2f, 0x30, 0x36, 0x3a, 0x00, 0x3b, 0x38, 0x2e, 0x04, 0x36, 0x38, 0x33, 0x3a};
static const unsigned char kS11[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x30, 0x3f, 0x2f, 0x30, 0x36, 0x3a, 0x00, 0x3b, 0x38, 0x2e, 0x04, 0x2a, 0x3c, 0x2a, 0x2a, 0x2e, 0x33, 0x05, 0x2f, 0x21, 0x29, 0x3b};
static const unsigned char kS12[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x30, 0x3f, 0x2f, 0x30, 0x36, 0x3a, 0x00, 0x3b, 0x38, 0x2e, 0x04, 0x28, 0x38, 0x2c, 0x3e, 0x31, 0x02, 0x39, 0x34, 0x2d, 0x37, 0x2a};
static const unsigned char kS13[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x30, 0x3f, 0x2f, 0x30, 0x36, 0x3a, 0x00, 0x3b, 0x38, 0x2e, 0x04, 0x28, 0x38, 0x2c, 0x3e, 0x31};
static const unsigned char kS14[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x30, 0x3f, 0x2f, 0x30, 0x36, 0x3a, 0x00, 0x3b, 0x38, 0x2e, 0x04, 0x28, 0x38, 0x2c, 0x3e, 0x31, 0x02, 0x34, 0x3a, 0x35, 0x3c};
static const unsigned char kS15[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x3b, 0x33, 0x3e, 0x34, 0x3d, 0x01, 0x38, 0x39, 0x29, 0x05, 0x35, 0x39, 0x34, 0x3b};
static const unsigned char kS16[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x3b, 0x33, 0x3e, 0x34, 0x3d, 0x01, 0x38, 0x39, 0x29, 0x05, 0x34, 0x3e, 0x3f, 0x2d, 0x3a, 0x28};
static const unsigned char kS17[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x3b, 0x33, 0x3e, 0x34, 0x3d, 0x01, 0x38, 0x39, 0x29, 0x05, 0x2f, 0x21, 0x29, 0x3b};
static const unsigned char kS18[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x29, 0x23, 0x2b, 0x3d, 0x06, 0x39, 0x3a, 0x28, 0x02, 0x34, 0x3a, 0x35, 0x3c};
static const unsigned char kS19[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x3b, 0x28, 0x3e, 0x3d};
static const unsigned char kS20[] = {0x3e, 0x2e, 0x35, 0x29, 0x70, 0x3c, 0x2f};
static const unsigned char kS21[] = {0x14, 0x3e, 0x20, 0x2c, 0x2d, 0x10, 0x3a, 0x3b, 0x29, 0x3e, 0x2c, 0x2a, 0x70, 0x2b, 0x24, 0x29};
static const unsigned char kS22[] = {0x3d, 0x37, 0x37, 0x3b, 0x3f, 0x33, 0x71, 0x30, 0x3f, 0x2f, 0x39, 0x3d, 0x3f, 0x2b, 0x3d, 0x73, 0x3e, 0x3a, 0x2c};
static const unsigned char kS23[] = {0x0f, 0x35, 0x31, 0x2d, 0x27, 0x19, 0x2e, 0x3c, 0x37, 0x3e, 0x2f, 0x36, 0x2c, 0x34};
static const unsigned char kS24[] = {0x1e, 0x3a, 0x2c, 0x38, 0x71, 0x12, 0x3d, 0x33, 0x3b, 0x3c, 0x3d, 0x3d, 0x71, 0x12, 0x39, 0x29, 0x3b, 0x3f, 0x39, 0x2d, 0x3f, 0x70, 0x3b, 0x31, 0x35, 0x39, 0x39, 0x35, 0x73, 0x32, 0x39, 0x29, 0x3b, 0x3f, 0x39, 0x2d, 0x3f, 0x71, 0x38, 0x3c, 0x2e};
static const unsigned char kS25[] = {0x17, 0x3e, 0x2c, 0x38, 0x3a, 0x3e, 0x28, 0x3c, 0x75, 0x3c, 0x34, 0x36, 0x3c, 0x3e, 0x30, 0x70, 0x37, 0x3e, 0x2c, 0x38, 0x3a, 0x3e, 0x28, 0x3c, 0x74, 0x3f, 0x39, 0x2d};
static const unsigned char kS26[] = {0x0f, 0x35, 0x31, 0x2d, 0x27, 0x19, 0x2e, 0x3c, 0x37, 0x3e, 0x2f, 0x36, 0x2c, 0x34, 0x72, 0x3b, 0x28, 0x3a, 0x35, 0x3c, 0x29, 0x30, 0x2e, 0x36, 0x75, 0x0e, 0x36, 0x30, 0x2a, 0x26, 0x1a, 0x2f, 0x3b, 0x36, 0x3d, 0x2e, 0x31, 0x2d, 0x37};
static const unsigned char kS27[] = {0x20, 0x33, 0x3d, 0x3c, 0x3a, 0x2a, 0x31, 0x2d, 0x74, 0x3a, 0x2d, 0x2d, 0x31};
static const unsigned char kS28[] = {0x20, 0x33, 0x3d, 0x3c, 0x3a, 0x2a, 0x31, 0x2d, 0x74, 0x34, 0x3a, 0x33, 0x3d};
static const unsigned char kS29[] = {0x20, 0x33, 0x3d, 0x3c, 0x3a, 0x2a, 0x31, 0x2d, 0x74, 0x28, 0x21, 0x34};
static const unsigned char kS30[] = {0x20, 0x33, 0x3d, 0x3c, 0x3a, 0x2a, 0x31, 0x2d, 0x74, 0x32, 0x34, 0x6b, 0x3d, 0x2f, 0x2c};
static const unsigned char kS31[] = {0x20, 0x33, 0x3d, 0x3c, 0x3a, 0x2a, 0x31, 0x2d, 0x74, 0x3e, 0x20, 0x29, 0x31, 0x2d, 0x28, 0x2f, 0x3b, 0x2c};
static const unsigned char kS32[] = {0x20, 0x33, 0x3d, 0x3c, 0x3a, 0x2a, 0x31, 0x2d, 0x74, 0x3d, 0x2d, 0x35, 0x32};
static const unsigned char kS33[] = {0x20, 0x33, 0x3d, 0x3c, 0x3a, 0x2a, 0x31, 0x2d, 0x74, 0x28, 0x31, 0x23, 0x3b};
static const unsigned char kS34[] = {0x33, 0x37, 0x6a, 0x3a, 0x2e, 0x2f, 0x03, 0x3b, 0x33, 0x3e, 0x34, 0x3d, 0x01, 0x38, 0x39, 0x29, 0x05, 0x3d, 0x34, 0x38, 0x39, 0x2c};
static const unsigned char kS35[] = {0x35, 0x3d, 0x3e, 0x2a, 0x3b, 0x2b, 0x2f, 0x73, 0x30, 0x28, 0x37, 0x37};
static const unsigned char kS36[] = {0x14, 0x3e, 0x20, 0x2c, 0x2d, 0x10, 0x3a, 0x3b, 0x29, 0x3e, 0x2c, 0x2a, 0x70, 0x37};
static const unsigned char kS37[] = {0x14, 0x3e, 0x20, 0x2c, 0x2d, 0x1b, 0x35, 0x3b, 0x3c, 0x75, 0x2c, 0x21, 0x2a};
static const unsigned char kS38[] = {0x35, 0x3d, 0x3e, 0x2a, 0x3b, 0x2b, 0x2f, 0x73, 0x37, 0x3a, 0x28};
static const unsigned char kS39[] = {0x35, 0x3d, 0x3e, 0x2a, 0x3b, 0x2b, 0x2f, 0x70, 0x2a, 0x29, 0x3d, 0x2f, 0x70, 0x32, 0x3d, 0x2d};
static const unsigned char kS40[] = {0x20, 0x33, 0x3d, 0x3c, 0x3a, 0x2a, 0x31, 0x2d, 0x74, 0x31, 0x2b, 0x36, 0x30, 0x37};
static const unsigned char kS41[] = {0x20, 0x33, 0x3d, 0x3c, 0x3a, 0x2a, 0x31, 0x2d, 0x74, 0x3f, 0x31, 0x3f, 0x38};
// Co huy dump cho cac ham C trong NexusMetadataDump.m (quet lau phai dung ngay).
volatile BOOL gNexusCancelFlag = NO;

// Doc file text tung dong (streaming, khong nap ca file vao RAM) — dung cho
// phan tich dump.cs, tim kiem va so sanh offsets.map.
static void zEachLine(NSString *path, void (^block)(NSString *line, BOOL *stop)) {
    NSInputStream *in = [NSInputStream inputStreamWithFileAtPath:path];
    if (!in) return;
    [in open];
    NSMutableData *buf = [NSMutableData data];
    uint8_t chunk[65536];
    BOOL stop = NO;
    NSInteger n;
    while (!stop && (n = [in read:chunk maxLength:sizeof(chunk)]) > 0) {
        [buf appendBytes:chunk length:(NSUInteger)n];
        NSUInteger start = 0;
        const uint8_t *bytes = (const uint8_t *)buf.bytes;
        NSUInteger blen = buf.length;
        for (NSUInteger i = 0; i < blen; i++) {
            if (bytes[i] == '\n') {
                NSString *line = [[NSString alloc] initWithData:[buf subdataWithRange:NSMakeRange(start, i - start)] encoding:NSUTF8StringEncoding];
                if (line) block(line, &stop);
                if (stop) break;
                start = i + 1;
            }
        }
        if (start > 0) [buf replaceBytesInRange:NSMakeRange(0, start) withBytes:NULL length:0];
    }
    if (!stop && buf.length > 0) {
        NSString *line = [[NSString alloc] initWithData:buf encoding:NSUTF8StringEncoding];
        if (line) block(line, &stop);
    }
    [in close];
}

static NSString *zJsonEsc(NSString *str) {
    if (!str) return @"";
    NSString *r = [str stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"];
    r = [r stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
    r = [r stringByReplacingOccurrencesOfString:@"\n" withString:@"\\n"];
    return r;
}

// Chuan hoa thanh dinh danh C hop le (cho NexusOffsets.h).
static NSString *zSanitizeIdent(NSString *str) {
    NSMutableString *r = [NSMutableString stringWithCapacity:str.length];
    for (NSUInteger i = 0; i < str.length; i++) {
        unichar c = [str characterAtIndex:i];
        BOOL ok = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_';
        if (ok) [r appendString:[NSString stringWithCharacters:&c length:1]];
        else [r appendString:@"_"];
    }
    if (r.length == 0 || ([r characterAtIndex:0] >= '0' && [r characterAtIndex:0] <= '9')) [r insertString:@"_" atIndex:0];
    return r;
}

// ---------------------------------------------------------------------------
// il2cpp API (opaque types, dlsym lúc runtime)
// ---------------------------------------------------------------------------
typedef struct Il2CppDomain Il2CppDomain;
typedef struct Il2CppAssembly Il2CppAssembly;
typedef struct Il2CppImage Il2CppImage;
typedef struct Il2CppClass Il2CppClass;
typedef struct MethodInfo MethodInfo;
typedef struct FieldInfo FieldInfo;
typedef struct Il2CppType Il2CppType;

typedef Il2CppDomain *(*FnDomainGet)(void);
typedef const Il2CppAssembly **(*FnDomainAssemblies)(const Il2CppDomain *, size_t *);
typedef const Il2CppImage *(*FnAssemblyImage)(const Il2CppAssembly *);
typedef const char *(*FnImageName)(const Il2CppImage *);
typedef size_t (*FnImageClassCount)(const Il2CppImage *);
typedef const Il2CppClass *(*FnImageGetClass)(const Il2CppImage *, size_t);
typedef const MethodInfo *(*FnClassMethods)(const Il2CppClass *, void **);
typedef const FieldInfo *(*FnClassFields)(const Il2CppClass *, void **);
typedef const char *(*FnClassName)(const Il2CppClass *);
typedef const char *(*FnClassNamespace)(const Il2CppClass *);
typedef const char *(*FnMethodName)(const MethodInfo *);
typedef const Il2CppType *(*FnMethodRet)(const MethodInfo *);
typedef uint8_t (*FnMethodParamCount)(const MethodInfo *);
typedef const Il2CppType *(*FnMethodParam)(const MethodInfo *, uint32_t);
typedef const char *(*FnMethodParamName)(const MethodInfo *, uint32_t);
typedef const char *(*FnFieldName)(const FieldInfo *);
typedef size_t (*FnFieldOffset)(const FieldInfo *);
typedef uint32_t (*FnFieldFlags)(const FieldInfo *); // FIELD_ATTRIBUTE_STATIC = 0x0010
typedef const Il2CppType *(*FnFieldType)(const FieldInfo *);
typedef char *(*FnTypeName)(const Il2CppType *);
typedef void (*FnFree)(void *);

// Tim symbol trong symtab cua 1 image (khi dlsym khong thay - vd symbol bi strip export).
static void *zSymInImage(const struct mach_header_64 *mh, intptr_t slide, const char *name) {
    if (!mh || !name) return NULL;
    uint64_t linkVmaddr = 0, linkFileoff = 0, linkFilesize = 0;
    uint32_t symoff = 0, nsyms = 0, stroff = 0, strsize = 0;
    const struct load_command *lc = (const struct load_command *)((const char *)mh + sizeof(struct mach_header_64));
    for (uint32_t k = 0; k < mh->ncmds; k++) {
        if (lc->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
            if (strncmp(seg->segname, "__LINKEDIT", 10) == 0) {
                linkVmaddr = seg->vmaddr; linkFileoff = seg->fileoff; linkFilesize = seg->filesize;
            }
        } else if (lc->cmd == LC_SYMTAB) {
            const struct symtab_command *sc = (const struct symtab_command *)lc;
            symoff = sc->symoff; nsyms = sc->nsyms; stroff = sc->stroff; strsize = sc->strsize;
        }
        lc = (const struct load_command *)((const char *)lc + lc->cmdsize);
    }
    if (nsyms == 0 || linkFilesize == 0) return NULL;
    if (symoff < linkFileoff || (uint64_t)symoff + (uint64_t)nsyms * sizeof(struct nlist_64) > linkFileoff + linkFilesize ||
        stroff < linkFileoff || (uint64_t)stroff + strsize > linkFileoff + linkFilesize) return NULL;
    uintptr_t linkBase = (uintptr_t)(linkVmaddr + (uint64_t)slide);
    const struct nlist_64 *syms = (const struct nlist_64 *)(linkBase + (symoff - linkFileoff));
    const char *strtab = (const char *)(linkBase + (stroff - linkFileoff));
    size_t nameLen = strlen(name);
    for (uint32_t si = 0; si < nsyms; si++) {
        const struct nlist_64 *sym = &syms[si];
        if (sym->n_type & N_STAB) continue;
        if (sym->n_un.n_strx >= strsize) continue;
        if (sym->n_value == 0) continue; // symbol import (khong dinh nghia), bo qua
        const char *sname = strtab + sym->n_un.n_strx;
        if (!sname || !*sname) continue;
        // Mach-O ten symbol co tien to "_" (vd "_il2cpp_domain_get").
        const char *cmp = (sname[0] == '_') ? sname + 1 : sname;
        if (strncmp(cmp, name, nameLen) == 0 && cmp[nameLen] == '\0') {
            return (void *)(uintptr_t)(sym->n_value + (uint64_t)slide);
        }
    }
    return NULL;
}

static void *zSym(const char *name) {
    // Cache ket qua (ca NULL) - tranh quet lai 1353 image symtab moi lan goi.
    // zSym duoc goi 5 lan cho cung 1 ten trong vong retry domainGet.
    static char g_symCacheNames[64][64];
    static void *g_symCachePtrs[64];
    static int g_symCacheCount = 0;
    for (int ci = 0; ci < g_symCacheCount; ci++) {
        if (strcmp(g_symCacheNames[ci], name) == 0) return g_symCachePtrs[ci];
    }
    void *p = dlsym(RTLD_DEFAULT, name);
    if (!p) {
        // il2cpp co the nam o image rieng (vd Lien Quan) -> quet tat ca image da load.
        uint32_t n = _dyld_image_count();
        for (uint32_t i = 0; i < n && !p; i++) {
            const char *path = _dyld_get_image_name(i);
            if (!path) continue;
            void *h = dlopen(path, RTLD_NOLOAD | RTLD_LAZY);
            if (h) {
                p = dlsym(h, name);
                if (p) break;
            }
            // Fallback: doc symtab truc tiep (khi symbol bi strip export).
            const struct mach_header_64 *mh = (const struct mach_header_64 *)_dyld_get_image_header(i);
            intptr_t slide = _dyld_get_image_vmaddr_slide(i);
            p = zSymInImage(mh, slide, name);
        }
    }
    if (g_symCacheCount < 64) {
        strncpy(g_symCacheNames[g_symCacheCount], name, 63);
        g_symCacheNames[g_symCacheCount][63] = '\0';
        g_symCachePtrs[g_symCacheCount] = p;
        g_symCacheCount++;
    }
    return p;
}

// ---------------------------------------------------------------------------
// Image range
// ---------------------------------------------------------------------------
// Cache range cua image: tinh 1 lan moi lan dump, tim bang binary search.
// (Ban cu goi zIR cho MOI method -> quet lai 1342 image + parse
// header moi lan -> treo voi app lon nhu Free Fire.)
static uintptr_t *g_imgBase = NULL;
static uintptr_t *g_imgEnd = NULL;
static uint32_t *g_imgSorted = NULL; // index image, sap xep theo base tang dan
static uint32_t g_imgCacheCount = 0;

static int cmpImageBase(const void *a, const void *b) {
    uintptr_t ba = g_imgBase[*(const uint32_t *)a];
    uintptr_t bb = g_imgBase[*(const uint32_t *)b];
    if (ba < bb) return -1;
    if (ba > bb) return 1;
    return 0;
}

static BOOL *g_imgInBundle = NULL; // image thuoc app bundle? (ObjC chi dump may image nay)
static BOOL g_fullOffset = NO;     // full offset: dump ca system framework

static void zBBF(NSString *bundlePath, uint32_t count) {
    free(g_imgInBundle);
    g_imgInBundle = NULL;
    if (count == 0) return;
    g_imgInBundle = (BOOL *)malloc(sizeof(BOOL) * count);
    if (!g_imgInBundle) return;
    for (uint32_t i = 0; i < count; i++) {
        if (g_fullOffset) { g_imgInBundle[i] = YES; continue; }
        if (!bundlePath) { g_imgInBundle[i] = YES; continue; } // khong xac dinh duoc bundle -> giu het
        const char *n = _dyld_get_image_name(i);
        g_imgInBundle[i] = (n && [[NSString stringWithUTF8String:n] hasPrefix:bundlePath]) ? YES : NO;
    }
}

static BOOL zIRU(uint32_t idx, uintptr_t *outBase, uintptr_t *outEnd) {
    const struct mach_header_64 *mh = (const struct mach_header_64 *)_dyld_get_image_header(idx);
    if (!mh) return NO;
    uintptr_t base = (uintptr_t)mh;
    uint64_t textSize = 0;
    const struct load_command *lc = (const struct load_command *)((const char *)mh + sizeof(struct mach_header_64));
    for (uint32_t i = 0; i < mh->ncmds; i++) {
        if (lc->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
            if (strncmp(seg->segname, "__TEXT", 6) == 0) textSize = seg->vmsize;
        }
        lc = (const struct load_command *)((const char *)lc + lc->cmdsize);
    }
    *outBase = base;
    *outEnd = base + (uintptr_t)textSize;
    return YES;
}

static void zBIC(uint32_t count) {
    free(g_imgBase); free(g_imgEnd); free(g_imgSorted);
    g_imgBase = NULL; g_imgEnd = NULL; g_imgSorted = NULL; g_imgCacheCount = 0;
    if (count == 0) return;
    g_imgBase = (uintptr_t *)malloc(sizeof(uintptr_t) * count);
    g_imgEnd = (uintptr_t *)malloc(sizeof(uintptr_t) * count);
    g_imgSorted = (uint32_t *)malloc(sizeof(uint32_t) * count);
    if (!g_imgBase || !g_imgEnd || !g_imgSorted) {
        free(g_imgBase); free(g_imgEnd); free(g_imgSorted);
        g_imgBase = NULL; g_imgEnd = NULL; g_imgSorted = NULL;
        return;
    }
    for (uint32_t i = 0; i < count; i++) {
        uintptr_t b = 0, e = 0;
        zIRU(i, &b, &e);
        g_imgBase[i] = b; g_imgEnd[i] = e; g_imgSorted[i] = i;
    }
    qsort(g_imgSorted, count, sizeof(uint32_t), cmpImageBase);
    g_imgCacheCount = count;
}

static BOOL zIR(uint32_t idx, uintptr_t *outBase, uintptr_t *outEnd) {
    if (idx < g_imgCacheCount && g_imgBase) {
        *outBase = g_imgBase[idx];
        *outEnd = g_imgEnd[idx];
        return YES;
    }
    return zIRU(idx, outBase, outEnd);
}

static int zIC(uintptr_t p, uint32_t count) {
    if (g_imgBase && count == g_imgCacheCount) {
        int lo = 0, hi = (int)g_imgCacheCount - 1, ans = -1;
        while (lo <= hi) {
            int mid = (lo + hi) / 2;
            uint32_t idx = g_imgSorted[mid];
            if (g_imgBase[idx] <= p) { ans = mid; lo = mid + 1; }
            else hi = mid - 1;
        }
        if (ans >= 0) {
            uint32_t idx = g_imgSorted[ans];
            if (p < g_imgEnd[idx]) return (int)idx;
        }
        return -1;
    }
    for (uint32_t i = 0; i < count; i++) {
        uintptr_t b = 0, e = 0;
        if (zIRU(i, &b, &e) && p >= b && p < e) return (int)i;
    }
    return -1;
}

static int cCN(const void *a, const void *b) {
    return strcmp(class_getName(*(Class *)a) ?: "", class_getName(*(Class *)b) ?: "");
}
static int cMN(const void *a, const void *b) {
    return strcmp(sel_getName(method_getName(*(Method *)a)) ?: "",
                  sel_getName(method_getName(*(Method *)b)) ?: "");
}

// ---------------------------------------------------------------------------
// Metadata-based il2cpp dump (khong can il2cpp API) - cho game strip symbol (vd AoV)
// Doc Il2CppGlobalMetadataHeader da giai ma trong bo nho + Il2CppMetadataRegistration
// + Il2CppCodeGenModule trong __DATA, dung metadata de dung dump.cs.
// Moi lan doc deu kiem tra bien (khong tin offset/count trong metadata).
// ---------------------------------------------------------------------------

// Metadata file structs (chi int32/uint32/uint16, khong co pointer, pack 4).
typedef struct { uint32_t nameIndex, namespaceIndex, customAttributeIndex, byvalTypeIndex, byrefTypeIndex, declaringTypeIndex, parentIndex, elementTypeIndex, genericContainerIndex, flags, fieldStart, methodStart, eventStart, propertyStart, nestedTypesStart, interfacesStart, vtableStart, interfaceOffsetsStart; uint16_t method_count, property_count, field_count, event_count, nested_type_count, vtable_count, interfaces_count, interface_offsets_count; uint32_t bitfield, token; } ZTypeDef24;
typedef struct { uint32_t nameIndex, namespaceIndex, customAttributeIndex, byvalTypeIndex, byrefTypeIndex, declaringTypeIndex, parentIndex, elementTypeIndex, rgctxStartIndex, rgctxCount, genericContainerIndex, flags, fieldStart, methodStart, eventStart, propertyStart, nestedTypesStart, interfacesStart, vtableStart, interfaceOffsetsStart; uint16_t method_count, property_count, field_count, event_count, nested_type_count, vtable_count, interfaces_count, interface_offsets_count; uint32_t bitfield, token; } ZTypeDef241;
typedef struct { uint32_t nameIndex, namespaceIndex, byvalTypeIndex, declaringTypeIndex, parentIndex, elementTypeIndex, genericContainerIndex, flags, fieldStart, methodStart, eventStart, propertyStart, nestedTypesStart, interfacesStart, vtableStart, interfaceOffsetsStart; uint16_t method_count, property_count, field_count, event_count, nested_type_count, vtable_count, interfaces_count, interface_offsets_count; uint32_t bitfield, token; } ZTypeDef27;
typedef struct { uint32_t nameIndex; int32_t declaringType, returnType, parameterStart, customAttributeIndex, genericContainerIndex; uint32_t token; uint16_t flags, iflags, slot, parameterCount; } ZMethodDef24;
typedef struct { uint32_t nameIndex; int32_t declaringType, returnType, parameterStart, customAttributeIndex, genericContainerIndex, methodIndex, invokerIndex, delegateWrapperIndex, rgctxStartIndex, rgctxCount; uint32_t token; uint16_t flags, iflags, slot, parameterCount; } ZMethodDef241;
typedef struct { uint32_t nameIndex; int32_t declaringType, returnType, parameterStart, genericContainerIndex; uint32_t token; uint16_t flags, iflags, slot, parameterCount; } ZMethodDef27;
typedef struct { uint32_t nameIndex; int32_t declaringType, returnType, returnParameterToken, parameterStart, genericContainerIndex; uint32_t token; uint16_t flags, iflags, slot, parameterCount; } ZMethodDef31;
typedef struct { uint32_t nameIndex; int32_t typeIndex, customAttributeIndex; uint32_t token; } ZFieldDef24;
typedef struct { uint32_t nameIndex; int32_t typeIndex; uint32_t token; } ZFieldDef27;
typedef struct { uint32_t nameIndex, token; int32_t customAttributeIndex, typeIndex; } ZParamDef24;
typedef struct { uint32_t nameIndex, token; int32_t typeIndex; } ZParamDef27;
typedef struct { uint32_t nameIndex; int32_t assemblyIndex, typeStart; uint32_t typeCount; int32_t exportedTypeStart; uint32_t exportedTypeCount; int32_t entryPointIndex; uint32_t token; } ZImageDef;
typedef struct { int32_t ownerIndex, type_argc, is_method, genericParameterStart; } ZGenericContainer;
typedef struct { int32_t ownerIndex; uint32_t nameIndex; int16_t constraintsStart, constraintsCount; uint16_t num, flags; } ZGenericParameter;
// Il2CppType trong binary (types[] cua MetadataRegistration). bits: attrs[0:16] type[16:24] num_mods[24:30] byref[30] pinned[31].
typedef struct { union { void *dummy; int32_t klassIndex; const void *type; void *array; int32_t genericParameterIndex; void *generic_class; } data; uint32_t bits; } ZIl2CppType;

typedef struct {
    const uint8_t *base; // header pointer (metadata start)
    const uint8_t *end;  // bound = image end
    uint32_t imgCount;
    int32_t version; // 24/27/29/30/31
    int hasRgctx;    // v24.1
    uint32_t stringOffset, stringSize;
    uint32_t methodsOffset, methodsSize;
    uint32_t fieldsOffset, fieldsSize;
    uint32_t parametersOffset, parametersSize;
    uint32_t genericContainersOffset, genericContainersSize;
    uint32_t genericParametersOffset, genericParametersSize;
    uint32_t typeDefinitionsOffset, typeDefinitionsSize;
    uint32_t imagesOffset, imagesSize;
    uint32_t assembliesOffset, assembliesSize;
    uint32_t totalSize; // tong kich thuoc metadata (de snapshot)
    uint32_t nestedTypesOffset, nestedTypesSize;
    uint32_t interfacesOffset, interfacesSize;
    uint32_t genericParameterConstraintsOffset, genericParameterConstraintsSize;
    uint32_t typeDefSize, methodDefSize, fieldDefSize, paramDefSize, imageDefSize;
    uint32_t typeDefCount, methodCount, fieldCount, paramCount, imageCount, assemblyCount, genericContainerCount, genericParamCount;
    const uint8_t *metaReg; // Il2CppMetadataRegistration* (NULL neu khong tim thay)
    uint32_t typesCount;    // tu metaReg
    uintptr_t typesPtr;     // Il2CppType** (tu metaReg)
    uintptr_t fieldOffsetsPtr; // int32_t* hoac pointer-array (tu metaReg, 0 neu khong co)
    uint32_t fieldOffsetsCount;
} ZMeta;

static BOOL zRd32At(const uint8_t *base, const uint8_t *end, uint32_t off, uint32_t *out) {
    if (!base || !end || !out) return NO;
    if (off > (uint32_t)(end - base) || sizeof(uint32_t) > (uint32_t)(end - base) - off) return NO;
    memcpy(out, base + off, sizeof(uint32_t));
    return YES;
}
// Doc 1 phan tu metadata tai offset (bytes), tra con tro hoac NULL neu vuot bien.
static BOOL zPtrInImage(uintptr_t p, uint32_t imgCount) {
    if (p == 0) return NO;
    return zIC(p, imgCount) >= 0;
}
// Doc C string tai pointer (gioi han trong image chua no). Tra NULL neu khong hop le.
static const char *zCStrAt(uintptr_t p, uint32_t imgCount, char *buf, size_t bufSize) {
    if (p == 0 || !buf || bufSize == 0) return NULL;
    int img = zIC(p, imgCount);
    if (img < 0) return NULL;
    uintptr_t b = 0, e = 0;
    if (!zIR((uint32_t)img, &b, &e)) return NULL;
    if (p < b || p >= e) return NULL;
    size_t maxLen = (size_t)(e - p);
    if (maxLen > bufSize - 1) maxLen = bufSize - 1;
    size_t i = 0;
    for (; i < maxLen; i++) {
        char c = ((const char *)p)[i];
        if (c == 0) { buf[i] = 0; return buf; }
        if ((unsigned char)c < 0x20 || (unsigned char)c > 0x7E) return NULL; // chi ASCII in duoc (ten module .dll)
        buf[i] = c;
    }
    return NULL; // khong co NUL
}
// Cac doan __DATA / __DATA_CONST cua image (start/end = dia chi runtime).
typedef struct { uintptr_t start, end; } ZRange;
static int zDataRanges(uint32_t imgIdx, ZRange *out, int maxOut) {
    int n = 0;
    const struct mach_header_64 *mh = (const struct mach_header_64 *)_dyld_get_image_header(imgIdx);
    if (!mh || !out || maxOut <= 0) return 0;
    intptr_t slide = _dyld_get_image_vmaddr_slide(imgIdx);
    const struct load_command *lc = (const struct load_command *)((const char *)mh + sizeof(struct mach_header_64));
    for (uint32_t k = 0; k < mh->ncmds && n < maxOut; k++) {
        if (lc->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
            if (strncmp(seg->segname, "__DATA", 6) == 0 || strncmp(seg->segname, "__DATA_CONST", 12) == 0) {
                out[n].start = (uintptr_t)(seg->vmaddr + (uint64_t)slide);
                out[n].end = out[n].start + (uintptr_t)seg->vmsize;
                n++;
            }
        }
        lc = (const struct load_command *)((const char *)lc + lc->cmdsize);
    }
    return n;
}
// Kiem tra header (da doc cac field co dinh) co hop le khong.
typedef struct { char name[256]; uintptr_t methodPointers; uint32_t methodPointerCount; } ZCodeGen;
@interface ZPW : UIWindow
@end
@implementation ZPW
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return (hit == self) ? nil : hit;
}
@end

@interface ZDC : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIWindow *fW;
@property (nonatomic, strong) UIButton *fB;
@property (nonatomic, strong) UIView *panel;
@property (nonatomic, strong) UITextView *lV;
@property (nonatomic, strong) UILabel *sLbl;
@property (nonatomic, strong) UIButton *dBtn;
@property (nonatomic, strong) NSMutableArray<UIButton *> *sideButtons;
@property (nonatomic, strong) UIView *dTab;
@property (nonatomic, strong) UIView *sTab;
@property (nonatomic, strong) UIView *aTab;
@property (nonatomic, strong) UIProgressView *pBar;
@property (nonatomic, strong) NSDictionary *cfg; // cau hinh UI tai tu GitHub (panel.json)
@property (nonatomic, strong) UIView *updateAlert;
@property (nonatomic, assign) BOOL dmp;
@property (nonatomic, assign) BOOL dmpCancel;
@property (nonatomic, assign) BOOL iDone;
@property (nonatomic, assign) BOOL csFailed; // dump.cs loi (khong lay duoc il2cpp)
// Cai dat (luu UserDefaults, prefix nexusdump.)
@property (nonatomic, assign) BOOL dE;   // tu dong dump khi mo app
@property (nonatomic, assign) BOOL dO;
@property (nonatomic, assign) BOOL dSy;
@property (nonatomic, assign) BOOL dI;
@property (nonatomic, assign) BOOL dER;
@property (nonatomic, assign) BOOL dFu;      // full offset: ca system framework
@property (nonatomic, assign) BOOL dJ;       // xuat them offsets.json + NexusOffsets.h
@property (nonatomic, assign) BOOL dDf;      // so sanh voi lan dump truoc (NexusDiff.txt)
@property (nonatomic, strong) UITextField *qF; // o tim kiem offset (tab Dump)
@property (nonatomic, assign) NSInteger sM; // 0 Nho, 1 Vua, 2 Lon, 3 Tuy chinh (keo goc)
@property (nonatomic, strong) NSMutableArray<UISwitch *> *allSwitches;
@property (nonatomic, strong) UILabel *tabTitleLabel;
@property (nonatomic, strong) UIImageView *tabTitleIcon;
@property (nonatomic, assign) BOOL cfgChecked; // da kiem tra panel.json lan dau chua
@property (nonatomic, assign) BOOL userClosedPanel; // user vua dong panel
@property (nonatomic, assign) UIBackgroundTaskIdentifier bgTask; // task giu dump chay khi app ra nen
@property (nonatomic, strong) UIView *autoloadView; // man hinh autoload luc moi vao app
@property (nonatomic, assign) BOOL autoloadFinished; // autoload chay xong chua
@property (nonatomic, assign) BOOL didShowAfterAutoload; // maybeShowAfterAutoload chi chay 1 lan (tranh rung 2 lan)
@property (nonatomic, strong) UIImageView *aboutAvatarView; // anh avatar tab About (de cap nhat khi tai xong)
@property (nonatomic, assign) BOOL avatarDownloading;
@property (nonatomic, assign) BOOL pendingUpdate; // co update doi sau autoload khong
@property (nonatomic, strong) NSMutableString *logBuf; // buffer log, flush theo dot (khong noi chuoi O(n^2) tren UI)
@property (nonatomic, assign) BOOL logFlushPending;
@end

// ---------------------------------------------------------------------------
@implementation ZDC

+ (instancetype)sh { static ZDC *s; static dispatch_once_t t; dispatch_once(&t, ^{ s = [ZDC new]; }); return s; }

- (UIColor *)bB { return [self cfgColor:@"accentColor" def:[UIColor colorWithRed:0.11 green:0.63 blue:0.95 alpha:1]]; }
- (UIColor *)bC { return [UIColor colorWithRed:0.00 green:0.82 blue:1.00 alpha:1]; }

// Log live: ghi vào panel + NSLog.
- (void)lg:(NSString *)fmt, ... {
    va_list ap; va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSLog(@"[ZDC] %@", msg);
    // Buffer log + flush theo dot (0.1s): tranh noi chuoi O(n^2) tren UITextView lam treo UI khi log to.
    @synchronized(self) {
        if (!self.logBuf) self.logBuf = [NSMutableString string];
        [self.logBuf appendFormat:@"%@\n", msg];
        if (self.logBuf.length > 200000) {
            [self.logBuf deleteCharactersInRange:NSMakeRange(0, self.logBuf.length - 200000)];
        }
        if (!self.logFlushPending) {
            self.logFlushPending = YES;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [self flushLog];
            });
        }
    }
}

// Day log buffer ra UI (1 lan / 0.1s), cat log UI giu ~100KB cuoi.
- (void)flushLog {
    NSString *chunk = nil;
    @synchronized(self) {
        self.logFlushPending = NO;
        chunk = [self.logBuf copy];
        [self.logBuf setString:@""];
    }
    if (!self.lV || chunk.length == 0) return;
    UIFont *font = self.lV.font ?: [UIFont monospacedSystemFontOfSize:12.5 weight:UIFontWeightRegular];
    UIColor *color = self.lV.textColor ?: [UIColor colorWithRed:0.7 green:1.0 blue:0.7 alpha:1];
    [self.lV.textStorage beginEditing];
    [self.lV.textStorage appendAttributedString:[[NSAttributedString alloc] initWithString:chunk attributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: color}]];
    if (self.lV.textStorage.length > 100000) {
        // Cat tu dau toi het dong dau tien sau moc 100KB (giu nguyen dong).
        NSString *full = self.lV.textStorage.string;
        NSUInteger cut = full.length - 100000;
        NSRange nl = [full rangeOfString:@"\n" options:0 range:NSMakeRange(cut, full.length - cut)];
        NSUInteger delEnd = (nl.location != NSNotFound) ? nl.location + 1 : cut;
        [self.lV.textStorage deleteCharactersInRange:NSMakeRange(0, delEnd)];
    }
    [self.lV.textStorage endEditing];
    [self.lV scrollRangeToVisible:NSMakeRange(self.lV.textStorage.length, 0)];
}

- (void)sS:(NSString *)s {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.sLbl.text = s;
        self.sLbl.textColor = [UIColor.whiteColor colorWithAlphaComponent:0.8];
    });
}
- (void)sSErr:(NSString *)s {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.sLbl.text = s;
        self.sLbl.textColor = [UIColor.redColor colorWithAlphaComponent:0.95];
    });
}

- (void)sP:(float)p {
    dispatch_async(dispatch_get_main_queue(), ^{ self.pBar.progress = p; });
}

// ---------------------------------------------------------------------------
// Cai dat (UserDefaults) + logo NexusSign + helpers UI
// ---------------------------------------------------------------------------
- (void)lS {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    // Tu dong Dump: doc trang thai DA LUU (tat la tat that, khong tu bat lai); chua co thi lay mac dinh tu panel.json.
    self.dE = [d objectForKey:zStr(kS27, sizeof(kS27))] ? [d boolForKey:zStr(kS27, sizeof(kS27))] : [self cfgBool:@"autoDumpDefault" def:YES];
    self.dO = [d objectForKey:zStr(kS28, sizeof(kS28))] ? [d boolForKey:zStr(kS28, sizeof(kS28))] : [self cfgBool:@"dumpObjCDefault" def:YES];
    self.dSy = [d objectForKey:zStr(kS29, sizeof(kS29))] ? [d boolForKey:zStr(kS29, sizeof(kS29))] : [self cfgBool:@"dumpSymbolsDefault" def:YES];
    self.dI = [d objectForKey:zStr(kS30, sizeof(kS30))] ? [d boolForKey:zStr(kS30, sizeof(kS30))] : [self cfgBool:@"dumpIl2cppDefault" def:YES];
    self.dER = [d objectForKey:zStr(kS31, sizeof(kS31))] ? [d boolForKey:zStr(kS31, sizeof(kS31))] : [self cfgBool:@"exportRawDefault" def:YES];
    self.dFu = [d objectForKey:zStr(kS32, sizeof(kS32))] ? [d boolForKey:zStr(kS32, sizeof(kS32))] : [self cfgBool:@"fullOffsetDefault" def:NO];
    self.dJ = [d objectForKey:zStr(kS40, sizeof(kS40))] ? [d boolForKey:zStr(kS40, sizeof(kS40))] : [self cfgBool:@"exportJsonDefault" def:YES];
    self.dDf = [d objectForKey:zStr(kS41, sizeof(kS41))] ? [d boolForKey:zStr(kS41, sizeof(kS41))] : [self cfgBool:@"diffDefault" def:YES];
}

// ---- Cau hinh UI tu xa (panel.json tren GitHub) ----
- (NSString *)cfgStr:(NSString *)key def:(NSString *)def {
    id v = self.cfg[key];
    return [v isKindOfClass:[NSString class]] ? v : def;
}
- (BOOL)cfgBool:(NSString *)key def:(BOOL)def {
    id v = self.cfg[key];
    return [v isKindOfClass:[NSNumber class]] ? [v boolValue] : def;
}
- (NSInteger)cfgInt:(NSString *)key def:(NSInteger)def {
    id v = self.cfg[key];
    return [v isKindOfClass:[NSNumber class]] ? [v integerValue] : def;
}
- (UIColor *)cfgColor:(NSString *)key def:(UIColor *)def {
    NSString *s = [self cfgStr:key def:nil];
    if (!s) return def;
    if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];
    if (s.length != 6) return def;
    unsigned int v = 0;
    if (![[NSScanner scannerWithString:s] scanHexInt:&v]) return def;
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0 green:((v >> 8) & 0xFF) / 255.0 blue:(v & 0xFF) / 255.0 alpha:1];
}
- (void)loadCfgCache {
    NSData *data = [NSData dataWithContentsOfFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"nexus-panel.json"]];
    if (!data) return;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([obj isKindOfClass:[NSDictionary class]]) self.cfg = obj;
}
// Giai quyet sau khi kiem tra panel.json: lan dau thi doi autoload xong moi hien panel/alert;
// co update thi chi hien alert (panel giu an, khong hien truoc).
- (void)cfgResolveWithUpdate:(BOOL)changed hadCache:(BOOL)hadCache {
    if (!self.cfgChecked) {
        self.cfgChecked = YES;
        self.pendingUpdate = (changed && hadCache);
        [self maybeShowAfterAutoload];
        return;
    }
    // Cac lan kiem tra sau (mo panel): chi xu ly khi co update that.
    if (!changed) return;
    if (!hadCache) {
        if (!self.panel.hidden) [self rP];
    } else {
        [self showUpdateAlert];
    }
}

// Hien panel/alert sau khi ca autoload va fetch deu xong.
// Rung may: 1 lan (canh bao) / 1s (load xong, cam giac thanh cong).
- (void)playVibrate {
    static void (*vibFn)(unsigned int) = NULL;
    static dispatch_once_t vibOnce;
    dispatch_once(&vibOnce, ^{
        void *h = dlopen("/System/Library/Frameworks/AudioToolbox.framework/AudioToolbox", RTLD_NOW);
        if (h) vibFn = (void (*)(unsigned int))dlsym(h, "AudioServicesPlaySystemSound");
    });
    if (vibFn) vibFn(4095); // kSystemSoundID_Vibrate
}
- (void)vibrate1s {
    [self playVibrate];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self playVibrate]; });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self playVibrate]; });
}

- (void)maybeShowAfterAutoload {
    if (self.didShowAfterAutoload) return; // chi chay 1 lan, tranh rung 2 lan
    if (!self.cfgChecked || !self.autoloadFinished) return;
    self.didShowAfterAutoload = YES;
    UIView *al = self.autoloadView;
    self.autoloadView = nil;
    [UIView animateWithDuration:0.3 animations:^{
        al.alpha = 0;
    } completion:^(BOOL f) {
        [al removeFromSuperview];
        if (self.pendingUpdate) {
            [self showUpdateAlert];
        } else if (!self.userClosedPanel) {
            // Hien panel muot (fade + scale), khong hien dot ngot.
            self.panel.alpha = 0;
            self.panel.hidden = NO;
            self.panel.transform = CGAffineTransformMakeScale(0.95, 0.95);
            [UIView animateWithDuration:0.35 animations:^{
                self.panel.alpha = 1;
                self.panel.transform = CGAffineTransformIdentity;
            }];
            [self vibrate1s]; // autoload xong -> rung 1s, cam giac load thanh cong
        }
    }];
}

// Man hinh autoload luc moi vao app: avatar + vong xoay (nhu alert update) + thanh tien trinh chay lien tuc.
- (void)showAutoload {
    CGRect sc = UIScreen.mainScreen.bounds; // can giua theo man hinh (khong dung fW.bounds, de bi lech)
    CGFloat w = MIN(280, sc.size.width - 64);
    CGFloat h = 140;
    UIView *al = [[UIView alloc] initWithFrame:CGRectMake((sc.size.width - w) / 2, (sc.size.height - h) / 2, w, h)];
    al.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    al.layer.cornerRadius = 20;
    al.layer.borderColor = [UIColor.whiteColor colorWithAlphaComponent:0.5].CGColor;
    al.layer.borderWidth = 1;
    al.layer.shadowColor = UIColor.blackColor.CGColor;
    al.layer.shadowOpacity = 0.3; al.layer.shadowRadius = 16; al.layer.shadowOffset = CGSizeMake(0, 8);
    al.clipsToBounds = YES;
    al.userInteractionEnabled = NO; // cham xuyen xuong game
    UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleLight]];
    blur.frame = al.bounds;
    blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [al addSubview:blur];
    UIView *dim = [[UIView alloc] initWithFrame:al.bounds];
    dim.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.55];
    dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [al addSubview:dim];
    // Avatar cua user + vong xoay (nhu alert update).
    CGFloat ax = (w - 48) / 2;
    UIView *avatarBox = [[UIView alloc] initWithFrame:CGRectMake(ax, 10, 48, 48)];
    avatarBox.layer.cornerRadius = 24;
    avatarBox.clipsToBounds = YES;
    avatarBox.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.08];
    NSData *avData = [NSData dataWithContentsOfFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"nexus-avatar.png"]];
    UIImage *avImg = avData ? [UIImage imageWithData:avData] : nil;
    if (avImg) {
        UIImageView *av = [[UIImageView alloc] initWithImage:avImg];
        av.frame = avatarBox.bounds;
        av.contentMode = UIViewContentModeScaleAspectFill;
        [avatarBox addSubview:av];
    } else {
        [avatarBox addSubview:[self zL:48]];
    }
    [al addSubview:avatarBox];
    UIView *ring = [[UIView alloc] initWithFrame:CGRectMake(ax - 4, 6, 56, 56)];
    ring.backgroundColor = UIColor.clearColor;
    CAShapeLayer *arc = [CAShapeLayer layer];
    arc.frame = ring.bounds;
    arc.fillColor = UIColor.clearColor.CGColor;
    arc.strokeColor = [UIColor colorWithRed:0.2 green:0.6 blue:1.0 alpha:1].CGColor;
    arc.lineWidth = 3;
    arc.lineCap = kCALineCapRound;
    arc.path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(28, 28) radius:25 startAngle:-M_PI_2 endAngle:-M_PI_2 + M_PI * 1.2 clockwise:YES].CGPath;
    [ring.layer addSublayer:arc];
    CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    spin.fromValue = @(0); spin.toValue = @(M_PI * 2); spin.duration = 1.2; spin.repeatCount = HUGE_VALF;
    [ring.layer addAnimation:spin forKey:@"spin"];
    [al addSubview:ring];
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(16, 70, w - 32, 20)];
    title.text = @"Nexus Dump";
    title.font = [self rF:16 w:UIFontWeightBold];
    title.textColor = UIColor.blackColor;
    title.textAlignment = NSTextAlignmentCenter;
    [al addSubview:title];
    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(16, 92, w - 32, 16)];
    sub.text = @"Đang tải…";
    sub.font = [self rF:12 w:UIFontWeightRegular];
    sub.textColor = [UIColor colorWithWhite:0.35 alpha:1];
    sub.textAlignment = NSTextAlignmentCenter;
    [al addSubview:sub];
    // Thanh tien trinh chay lien tuc (truot qua lai, khong dung yen o 100%).
    CGFloat trackW = w - 40;
    UIView *track = [[UIView alloc] initWithFrame:CGRectMake(20, h - 20, trackW, 5)];
    track.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.12];
    track.layer.cornerRadius = 2.5;
    track.clipsToBounds = YES;
    [al addSubview:track];
    CGFloat fillW = trackW * 0.4;
    UIView *fill = [[UIView alloc] initWithFrame:CGRectMake(-fillW, 0, fillW, 5)];
    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.frame = CGRectMake(0, 0, fillW, 5);
    grad.colors = @[(id)[UIColor colorWithRed:0.11 green:0.63 blue:0.95 alpha:1].CGColor,
                    (id)[UIColor colorWithRed:0.00 green:0.82 blue:1.00 alpha:1].CGColor,
                    (id)[UIColor colorWithRed:0.55 green:0.25 blue:1.00 alpha:1].CGColor];
    grad.startPoint = CGPointMake(0, 0.5); grad.endPoint = CGPointMake(1, 0.5);
    [fill.layer addSublayer:grad];
    [track addSubview:fill];
    self.autoloadView = al;
    [self.fW addSubview:al];
    [UIView animateWithDuration:1.0 delay:0 options:UIViewAnimationOptionRepeat | UIViewAnimationOptionCurveEaseInOut animations:^{
        fill.frame = CGRectMake(trackW, 0, fillW, 5);
    } completion:nil];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self.autoloadFinished = YES;
        [self maybeShowAfterAutoload];
    });
}

- (void)fetchCfg {
    NSDictionary *oldCfg = self.cfg ?: @{};
    BOOL hadCache = (self.cfg != nil);
    NSString *urlStr = [NSString stringWithFormat:@"https://raw.githubusercontent.com/OpsNexusDev/FindOffsetUnity/main/Tweaks/NexusOffsetDump/panel.json?t=%lld", (long long)[[NSDate date] timeIntervalSince1970]];
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) { [self cfgResolveWithUpdate:NO hadCache:hadCache]; return; }
    NSURLSessionConfiguration *conf = [NSURLSessionConfiguration defaultSessionConfiguration];
    conf.timeoutIntervalForRequest = 5;
    NSURLSession *sess = [NSURLSession sessionWithConfiguration:conf];
    [[sess dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        if (!data || err) { dispatch_async(dispatch_get_main_queue(), ^{ [self cfgResolveWithUpdate:NO hadCache:hadCache]; }); return; }
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![obj isKindOfClass:[NSDictionary class]]) { dispatch_async(dispatch_get_main_queue(), ^{ [self cfgResolveWithUpdate:NO hadCache:hadCache]; }); return; }
        NSData *oldData = [NSJSONSerialization dataWithJSONObject:oldCfg options:0 error:nil];
        NSData *newData = [NSJSONSerialization dataWithJSONObject:obj options:0 error:nil];
        if ([oldData isEqualToData:newData]) { dispatch_async(dispatch_get_main_queue(), ^{ [self cfgResolveWithUpdate:NO hadCache:hadCache]; }); return; } // khong doi -> im lang
        [data writeToFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"nexus-panel.json"] atomically:YES];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.cfg = obj;
            [self cfgResolveWithUpdate:YES hadCache:hadCache];
        });
    }] resume];
}

// Alert thong bao cap nhat giao dien: kinh mo sang giua man hinh,
// avatar + vong xoay, thanh tien trinh gradient 5s, rung may 1 cai, roi tu thoat app.
- (void)showUpdateAlert {
    if (self.updateAlert) return;
    [self playVibrate]; // rung 1 cai khi alert hien
    CGRect sc = UIScreen.mainScreen.bounds; // can giua theo man hinh (khong dung fW.bounds, de bi lech)
    CGFloat w = MIN(280, sc.size.width - 64);
    CGFloat h = 140;
    UIView *alert = [[UIView alloc] initWithFrame:CGRectMake((sc.size.width - w) / 2, (sc.size.height - h) / 2, w, h)];
    alert.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    alert.userInteractionEnabled = NO;
    alert.layer.shadowColor = UIColor.blackColor.CGColor;
    alert.layer.shadowOpacity = 0.25; alert.layer.shadowRadius = 16; alert.layer.shadowOffset = CGSizeMake(0, 8);
    UIView *body = [[UIView alloc] initWithFrame:alert.bounds];
    body.layer.cornerRadius = 20;
    body.clipsToBounds = YES;
    body.layer.borderColor = [UIColor.whiteColor colorWithAlphaComponent:0.5].CGColor;
    body.layer.borderWidth = 1;
    [alert addSubview:body];
    UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleLight]];
    blur.frame = body.bounds;
    [body addSubview:blur];
    UIView *dim = [[UIView alloc] initWithFrame:body.bounds];
    dim.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.55];
    [body addSubview:dim];
    // Avatar + vong xoay (nho gon).
    CGFloat ax = (w - 48) / 2;
    UIView *avatarBox = [[UIView alloc] initWithFrame:CGRectMake(ax, 10, 48, 48)];
    avatarBox.layer.cornerRadius = 24;
    avatarBox.clipsToBounds = YES;
    avatarBox.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.08];
    NSData *avData = [NSData dataWithContentsOfFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"nexus-avatar.png"]];
    UIImage *avImg = avData ? [UIImage imageWithData:avData] : nil;
    if (avImg) {
        UIImageView *av = [[UIImageView alloc] initWithImage:avImg];
        av.frame = avatarBox.bounds;
        av.contentMode = UIViewContentModeScaleAspectFill;
        [avatarBox addSubview:av];
    } else {
        [avatarBox addSubview:[self zL:48]];
    }
    [body addSubview:avatarBox];
    UIView *ring = [[UIView alloc] initWithFrame:CGRectMake(ax - 4, 6, 56, 56)];
    ring.backgroundColor = UIColor.clearColor;
    CAShapeLayer *arc = [CAShapeLayer layer];
    arc.frame = ring.bounds;
    arc.fillColor = UIColor.clearColor.CGColor;
    arc.strokeColor = [UIColor colorWithRed:0.2 green:0.6 blue:1.0 alpha:1].CGColor;
    arc.lineWidth = 3;
    arc.lineCap = kCALineCapRound;
    arc.path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(28, 28) radius:25 startAngle:-M_PI_2 endAngle:-M_PI_2 + M_PI * 1.2 clockwise:YES].CGPath;
    [ring.layer addSublayer:arc];
    CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    spin.fromValue = @(0); spin.toValue = @(M_PI * 2); spin.duration = 1.2; spin.repeatCount = HUGE_VALF;
    [ring.layer addAnimation:spin forKey:@"spin"];
    [body addSubview:ring];
    // Tieu de.
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(16, 64, w - 32, 20)];
    title.text = @"Đang cập nhật giao diện…";
    title.font = [self rF:16 w:UIFontWeightBold];
    title.textColor = [UIColor colorWithWhite:0.08 alpha:1];
    title.textAlignment = NSTextAlignmentCenter;
    [body addSubview:title];
    // Thanh tien trinh gradient (chay 0 -> 100% trong 5s).
    UIView *track = [[UIView alloc] initWithFrame:CGRectMake(20, h - 20, w - 40, 5)];
    track.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.12];
    track.layer.cornerRadius = 2.5;
    track.clipsToBounds = YES;
    [body addSubview:track];
    UIView *fill = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 0, 5)];
    fill.clipsToBounds = YES;
    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.frame = CGRectMake(0, 0, w - 40, 5);
    grad.colors = @[(id)[UIColor colorWithRed:0.2 green:0.6 blue:1.0 alpha:1].CGColor,
                    (id)[UIColor colorWithRed:0.0 green:0.85 blue:1.0 alpha:1].CGColor,
                    (id)[UIColor colorWithRed:0.6 green:0.3 blue:1.0 alpha:1].CGColor];
    grad.startPoint = CGPointMake(0, 0.5); grad.endPoint = CGPointMake(1, 0.5);
    [fill.layer addSublayer:grad];
    [track addSubview:fill];
    self.updateAlert = alert;
    [self.fW addSubview:alert];
    alert.alpha = 0;
    alert.transform = CGAffineTransformMakeScale(0.9, 0.9);
    [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0.5 options:0 animations:^{
        alert.alpha = 1;
        alert.transform = CGAffineTransformIdentity;
    } completion:nil];
    [UIView animateWithDuration:5 delay:0 options:UIViewAnimationOptionCurveLinear animations:^{
        fill.frame = CGRectMake(0, 0, w - 40, 5);
    } completion:nil];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self vibrate1s]; // alert xong -> rung 1s, cam giac load thanh cong, roi moi thoat
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            exit(0); // thoat app, mo lai la thay giao dien moi
        });
    });
}

- (void)sSv {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    [d setBool:self.dE forKey:zStr(kS27, sizeof(kS27))];
    [d setBool:self.dO forKey:zStr(kS28, sizeof(kS28))];
    [d setBool:self.dSy forKey:zStr(kS29, sizeof(kS29))];
    [d setBool:self.dI forKey:zStr(kS30, sizeof(kS30))];
    [d setBool:self.dER forKey:zStr(kS31, sizeof(kS31))];
    [d setBool:self.dFu forKey:zStr(kS32, sizeof(kS32))];
    [d setBool:self.dJ forKey:zStr(kS40, sizeof(kS40))];
    [d setBool:self.dDf forKey:zStr(kS41, sizeof(kS41))];
}

// Logo NexusSign: chu Z neon (cyan -> tim -> hong) tren nen toi.
- (UIView *)zL:(CGFloat)s {
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, s, s)];
    CATextLayer *text = [CATextLayer layer];
    text.string = @"Z";
    text.font = (__bridge CFTypeRef _Nullable)(@"ArialRoundedMTBold");
    text.fontSize = s * 0.82;
    text.alignmentMode = kCAAlignmentCenter;
    text.frame = CGRectMake(0, -s * 0.06, s, s);
    text.contentsScale = UIScreen.mainScreen.scale;
    CAGradientLayer *g = [CAGradientLayer layer];
    g.frame = v.bounds;
    g.colors = @[(__bridge id)[UIColor colorWithRed:0.00 green:0.85 blue:1.00 alpha:1].CGColor,
                 (__bridge id)[UIColor colorWithRed:0.55 green:0.30 blue:1.00 alpha:1].CGColor,
                 (__bridge id)[UIColor colorWithRed:1.00 green:0.30 blue:0.60 alpha:1].CGColor];
    g.startPoint = CGPointMake(0, 0); g.endPoint = CGPointMake(1, 1);
    g.mask = text;
    [v.layer addSublayer:g];
    return v;
}

- (UIColor *)acc { return [UIColor colorWithRed:1.0 green:0.35 blue:0.12 alpha:1]; } // cam accent kieu panel mau

// Phong bo tron (SF Pro Rounded) kieu panel mau.
- (UIFont *)rF:(CGFloat)size w:(UIFontWeight)w {
    UIFontDescriptor *d = [UIFontDescriptor preferredFontDescriptorWithTextStyle:UIFontTextStyleBody];
    d = [d fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    d = [d fontDescriptorByAddingAttributes:@{UIFontDescriptorTraitsAttribute: @{UIFontWeightTrait: @(w)}}];
    return [UIFont fontWithDescriptor:d size:size];
}

- (void)st {
    @try {
        if (zDA()) return; // debugger dinh kem -> khong chay
        [self loadCfgCache]; // cau hinh UI da cache tu lan mo truoc
        [self lS];
        [self prefetchAvatar]; // tai avatar som, nut noi hien avatar ngay khi tai xong (khong doi toi bP)
        UIWindowScene *scene = nil;
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
            if ([s isKindOfClass:[UIWindowScene class]] && s.activationState == UISceneActivationStateForegroundActive) { scene = (UIWindowScene *)s; break; }
        }
        if (!scene) { for (UIScene *s in UIApplication.sharedApplication.connectedScenes) { if ([s isKindOfClass:[UIWindowScene class]]) { scene = (UIWindowScene *)s; break; } } }

        CGRect screen = UIScreen.mainScreen.bounds;
        CGFloat size = 56;
        self.fW = scene ? [[ZPW alloc] initWithWindowScene:scene] : [[ZPW alloc] initWithFrame:screen];
        self.fW.frame = screen;
        self.fW.windowLevel = UIWindowLevelAlert + 1;
        self.fW.backgroundColor = UIColor.clearColor;
        // Host VC trong suot de present UIDocumentPicker (view tat tuong tac -> cham xuyen).
        UIViewController *host = [UIViewController new];
        host.view.userInteractionEnabled = NO;
        self.fW.rootViewController = host;

        self.fB = [UIButton buttonWithType:UIButtonTypeCustom];
        self.fB.frame = CGRectMake(screen.size.width - size, screen.size.height / 2 - size / 2, size, size);
        self.fB.layer.cornerRadius = size / 2;
        self.fB.backgroundColor = [UIColor colorWithRed:0.04 green:0.04 blue:0.09 alpha:1];
        self.fB.layer.borderColor = [UIColor.whiteColor colorWithAlphaComponent:0.25].CGColor;
        self.fB.layer.borderWidth = 1;
        self.fB.layer.shadowColor = UIColor.blackColor.CGColor; // bong den nhe, khong neon
        self.fB.layer.shadowOpacity = 0.3; self.fB.layer.shadowRadius = 8;
        self.fB.layer.shadowOffset = CGSizeMake(0, 4);
        self.fB.clipsToBounds = YES; // anh avatar cat theo hinh tron nut
        self.fB.adjustsImageWhenHighlighted = NO;
        [self setFloatAvatar]; // nut noi = avatar user (khong con chu Z)
        [self.fB addTarget:self action:@selector(tP) forControlEvents:UIControlEventTouchUpInside];
        [self.fB addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dFl:)]];
        [self.fW addSubview:self.fB];

        [self bP];
        self.panel.hidden = YES; // an panel san, chi hien sau khi kiem tra update xong (khong hien panel truoc alert)
        [self showAutoload]; // man hinh autoload luc moi vao (loading + thanh tien trinh), roi moi hien panel
        self.fW.hidden = NO;
        [self fetchCfg]; // lay panel.json moi nhat tren GitHub, co thay doi thi dung lai panel
        // Xoay ngang/doc: dung lai panel + keo nut noi vao trong man hinh.
        [[UIDevice currentDevice] beginGeneratingDeviceOrientationNotifications];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(hO)
                                                     name:UIDeviceOrientationDidChangeNotification object:nil];
        // Mo panel ngay + chay dump neu bat tu dong.
        if (self.dE) [self sD];
        else [self lg:@"Tự động dump: TẮT"];
    } @catch (NSException *e) {}
}

- (void)hO {
    UIDeviceOrientation o = UIDevice.currentDevice.orientation;
    if (o != UIDeviceOrientationPortrait && o != UIDeviceOrientationLandscapeLeft &&
        o != UIDeviceOrientationLandscapeRight && o != UIDeviceOrientationPortraitUpsideDown) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        CGRect b = UIScreen.mainScreen.bounds;
        CGFloat r = 28;
        CGPoint c = self.fB.center;
        c.x = MAX(r, MIN(b.size.width - r, c.x));
        c.y = MAX(r + 40, MIN(b.size.height - r - 40, c.y));
        self.fB.center = c;
        [self rP];
    });
}

// Dung lai panel (giữ lg + tab) — dung khi doi kich thuoc / xoay man hinh.
- (void)rP {
    NSString *savedLog = self.lV.text ?: @"";
    NSInteger savedTab = self.dTab.hidden ? (self.sTab.hidden ? 2 : 1) : 0;
    BOOL wasHidden = self.panel.hidden;
    [self.panel removeFromSuperview];
    self.panel = nil;
    [self bP];
    self.panel.hidden = wasHidden;
    self.lV.text = savedLog;
    NSRange end = NSMakeRange(self.lV.text.length, 0);
    [self.lV scrollRangeToVisible:end];
    [self sideTap:self.sideButtons[savedTab]];
}

- (void)dFl:(UIPanGestureRecognizer *)pan {
    CGPoint t = [pan translationInView:self.fW];
    CGPoint c = self.fB.center;
    c.x += t.x; c.y += t.y;
    CGRect b = self.fW.bounds;
    CGFloat r = 28;
    c.x = MAX(r, MIN(b.size.width - r, c.x));
    c.y = MAX(r + 4, MIN(b.size.height - r - 4, c.y)); // cho len sat mep tren/duoi (chi chua 4pt)
    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        // Tha ra -> dinh vao mep trai/phai gan nhat (kieu AssistiveTouch).
        CGFloat targetX = (c.x < b.size.width / 2) ? r : b.size.width - r;
        [UIView animateWithDuration:0.2 animations:^{
            self.fB.center = CGPointMake(targetX, c.y);
        }];
    } else {
        self.fB.center = c;
    }
    [pan setTranslation:CGPointZero inView:self.fW];
}

- (void)bP {
    CGRect screen = UIScreen.mainScreen.bounds;
    // Panel noi giua man hinh, chua khoang game xung quanh (khong dinh sat mep):
    // ngang -> 68% rong, 92% cao; doc -> 92% rong, 82% cao.
    BOOL land = screen.size.width > screen.size.height;
    CGSize sz = CGSizeMake(screen.size.width * (land ? 0.68 : 0.92), screen.size.height * (land ? 0.92 : 0.82));
    CGFloat w = sz.width, h = sz.height;
    self.allSwitches = [NSMutableArray array];
    self.panel = [[UIView alloc] initWithFrame:CGRectMake((screen.size.width - w) / 2, (screen.size.height - h) / 2, w, h)];
    self.panel.layer.cornerRadius = 22;
    self.panel.layer.shadowColor = [UIColor colorWithRed:1.0 green:0.35 blue:0.12 alpha:1].CGColor; // glow cam quanh panel
    self.panel.layer.shadowOpacity = 0.35; self.panel.layer.shadowRadius = 24;
    self.panel.layer.shadowOffset = CGSizeMake(0, 8);
    self.panel.layer.borderColor = [UIColor.whiteColor colorWithAlphaComponent:0.18].CGColor;
    self.panel.layer.borderWidth = 1;
    self.panel.clipsToBounds = YES;
    [self.fW addSubview:self.panel];

    UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
    blur.frame = self.panel.bounds;
    blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.panel addSubview:blur];

    // Lop nen gan duc (panel mau sac, khong bi game phia sau lam duc mau).
    UIView *dim = [[UIView alloc] initWithFrame:self.panel.bounds];
    dim.backgroundColor = [UIColor colorWithRed:0.05 green:0.05 blue:0.08 alpha:0.96];
    dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.panel addSubview:dim];

    // Sidebar trai = cot doc full chieu cao, sat mep trai (kieu panel mau).
    CGFloat sidebarW = (w < 500) ? 100 : 120;
    CGFloat cw = w - sidebarW; // rong vung noi dung (sau sidebar)
    UIView *side = [[UIView alloc] initWithFrame:CGRectMake(0, 0, sidebarW, h)];
    side.autoresizingMask = UIViewAutoresizingFlexibleHeight;
    side.backgroundColor = [UIColor colorWithWhite:0 alpha:0.25];
    [self.panel addSubview:side];
    // Duong chia doc giua sidebar va noi dung.
    UIView *sideDiv = [[UIView alloc] initWithFrame:CGRectMake(sidebarW - 1, 0, 1, h)];
    sideDiv.autoresizingMask = UIViewAutoresizingFlexibleHeight;
    sideDiv.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.1];
    [self.panel addSubview:sideDiv];

    // Thanh tiêu đề = tay cầm kéo panel (chi tren vung noi dung, sau sidebar).
    CGFloat pad = 16;
    UIView *handle = [[UIView alloc] initWithFrame:CGRectMake(sidebarW, 0, cw, 48)];
    handle.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.panel addSubview:handle];
    UIPanGestureRecognizer *panelPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dPn:)];
    panelPan.delegate = self;
    [handle addGestureRecognizer:panelPan];

    // Tieu de tab hien tai (kieu panel mau): icon + ten tab viet hoa, mau cam, sat nhau.
    self.tabTitleIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrow.down.to.line"]];
    self.tabTitleIcon.tintColor = [self acc];
    self.tabTitleIcon.contentMode = UIViewContentModeScaleAspectFit;
    self.tabTitleIcon.frame = CGRectMake(pad, 12, 24, 24);
    [handle addSubview:self.tabTitleIcon];
    self.tabTitleLabel = [[UILabel alloc] initWithFrame:CGRectMake(pad + 32, 11, cw - pad - 32 - 48, 26)];
    self.tabTitleLabel.text = @"DUMP";
    self.tabTitleLabel.font = [self rF:20 w:UIFontWeightBold];
    self.tabTitleLabel.textColor = [self acc];
    [handle addSubview:self.tabTitleLabel];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(cw - 40, 10, 28, 28);
    close.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [close setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    close.tintColor = [self acc];
    [close addTarget:self action:@selector(tP) forControlEvents:UIControlEventTouchUpInside];
    [handle addSubview:close];

    // Nut sidebar (kieu panel mau): icon + nhan, rai deu doc, can giua nut.
    self.sideButtons = [NSMutableArray array];
    NSArray *sideTitles = @[@"Dump", @"Cài đặt", @"About"];
    NSArray *sideIcons = @[@"arrow.down.to.line", @"gearshape", @"info.circle"];
    CGFloat sideH = side.bounds.size.height;
    // Nut sidebar gon o tren (khong rai deu gay trong): icon + nhan, cach nhau 12.
    CGFloat btnH = 60;
    CGFloat gap = 12;
    CGFloat startY = 20;
    for (NSInteger i = 0; i < 3; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(8, startY + i * (btnH + gap), sidebarW - 16, btnH);
        b.layer.cornerRadius = 12;
        b.tag = i;
        [b addTarget:self action:@selector(sideTap:) forControlEvents:UIControlEventTouchUpInside];
        // Icon outline SF Symbols (co san cua Apple, khong tu ve) + nhan ben duoi, can giua nut.
        CGFloat imgSize = 24;
        CGFloat labelH = 16;
        CGFloat iconY = MAX(2, (btnH - imgSize - 4 - labelH) / 2);
        UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:sideIcons[i]]];
        icon.tintColor = UIColor.whiteColor;
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.frame = CGRectMake((sidebarW - 16 - imgSize) / 2, iconY, imgSize, imgSize);
        icon.userInteractionEnabled = NO;
        [b addSubview:icon];
        UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(0, iconY + imgSize + 4, sidebarW - 16, labelH)];
        lbl.text = sideTitles[i];
        lbl.font = [self rF:14 w:UIFontWeightBold];
        lbl.textColor = UIColor.whiteColor;
        lbl.textAlignment = NSTextAlignmentCenter;
        lbl.userInteractionEnabled = NO;
        [b addSubview:lbl];
        [side addSubview:b];
        [self.sideButtons addObject:b];
    }
    UILabel *brand = [[UILabel alloc] initWithFrame:CGRectMake(0, sideH - 26, sidebarW, 22)];
    brand.autoresizingMask = UIViewAutoresizingFlexibleTopMargin;
    brand.text = [self cfgStr:@"brand" def:@"NexusDev"]; brand.font = [UIFont boldSystemFontOfSize:14];
    brand.textColor = [self cfgColor:@"brandColor" def:[UIColor colorWithRed:1.0 green:0.84 blue:0.0 alpha:1]];
    brand.textAlignment = NSTextAlignmentCenter;
    brand.hidden = (sideH - 26 < 8 + 3 * (btnH + 8) + 8);
    [side addSubview:brand];
    [self updateSideButtons];

    // Vung noi dung: sau sidebar, duoi thanh tieu de, padding deu 16.
    CGFloat contentY = 48;
    CGFloat contentH = h - contentY - 16;
    CGFloat contentX = sidebarW;

    // ---- Tab Dump ----
    self.dTab = [[UIView alloc] initWithFrame:CGRectMake(contentX, contentY, cw, contentH)];
    self.dTab.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    BOOL wide = (cw >= 420);
    CGFloat quickH = wide ? 40 : 72;
    CGFloat bottomY = contentH - 42;
    CGFloat row1Y = wide ? bottomY : bottomY - 8 - 42;
    CGFloat exportY = bottomY;
    CGFloat statusY = row1Y - 8 - 20;
    CGFloat progY = statusY - 6 - 4;
    CGFloat logY = quickH + 8 + 48;
    CGFloat logH = progY - 8 - logY;
    // Hang toggle nhanh: rong = 1 hang 2 toggle, hep = xep doc (dong bo voi tab Cai dat).
    UIView *quickRow = [[UIView alloc] initWithFrame:CGRectMake(pad, 0, cw - pad * 2, quickH)];
    quickRow.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    quickRow.backgroundColor = [UIColor colorWithRed:0.11 green:0.11 blue:0.12 alpha:1];
    quickRow.layer.cornerRadius = 12;
    UISwitch *qAuto = [UISwitch new];
    qAuto.on = self.dE; qAuto.tag = 1;
    qAuto.onTintColor = [UIColor colorWithRed:0.13 green:0.77 blue:0.37 alpha:1];
    [qAuto addTarget:self action:@selector(sC:) forControlEvents:UIControlEventValueChanged];
    UISwitch *qFull = [UISwitch new];
    qFull.on = self.dFu; qFull.tag = 6;
    qFull.onTintColor = [UIColor colorWithRed:0.13 green:0.77 blue:0.37 alpha:1];
    [qFull addTarget:self action:@selector(sC:) forControlEvents:UIControlEventValueChanged];
    if (wide) {
        CGFloat half = (cw - pad * 2) / 2;
        UILabel *qAutoLbl = [[UILabel alloc] initWithFrame:CGRectMake(12, 10, 110, 20)];
        qAutoLbl.text = @"Tự động Dump"; qAutoLbl.font = [self rF:14 w:UIFontWeightBold]; qAutoLbl.textColor = UIColor.whiteColor;
        [quickRow addSubview:qAutoLbl];
        qAuto.frame = CGRectMake(126, 5, 51, 31);
        [quickRow addSubview:qAuto];
        UILabel *qFullLbl = [[UILabel alloc] initWithFrame:CGRectMake(half + 12, 10, 110, 20)];
        qFullLbl.text = @"Full offset"; qFullLbl.font = [self rF:14 w:UIFontWeightBold]; qFullLbl.textColor = UIColor.whiteColor;
        [quickRow addSubview:qFullLbl];
        qFull.frame = CGRectMake(half + 126, 5, 51, 31);
        [quickRow addSubview:qFull];
    } else {
        UILabel *qAutoLbl = [[UILabel alloc] initWithFrame:CGRectMake(12, 8, 140, 20)];
        qAutoLbl.text = @"Tự động Dump"; qAutoLbl.font = [self rF:14 w:UIFontWeightBold]; qAutoLbl.textColor = UIColor.whiteColor;
        [quickRow addSubview:qAutoLbl];
        qAuto.frame = CGRectMake(cw - pad * 2 - 51 - 12, 4, 51, 31);
        [quickRow addSubview:qAuto];
        UIView *qDiv = [[UIView alloc] initWithFrame:CGRectMake(12, 36, cw - pad * 2 - 24, 1)];
        qDiv.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.1];
        [quickRow addSubview:qDiv];
        UILabel *qFullLbl = [[UILabel alloc] initWithFrame:CGRectMake(12, 44, 140, 20)];
        qFullLbl.text = @"Full offset"; qFullLbl.font = [self rF:14 w:UIFontWeightBold]; qFullLbl.textColor = UIColor.whiteColor;
        [quickRow addSubview:qFullLbl];
        qFull.frame = CGRectMake(cw - pad * 2 - 51 - 12, 40, 51, 31);
        [quickRow addSubview:qFull];
    }
    [self.allSwitches addObject:qAuto];
    [self.allSwitches addObject:qFull];
    [self.dTab addSubview:quickRow];
    // Hang tim kiem offset: go ten class/field/method -> in ket qua vao log.
    UIView *searchRow = [[UIView alloc] initWithFrame:CGRectMake(pad, quickH + 8, cw - pad * 2, 40)];
    searchRow.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    searchRow.backgroundColor = [UIColor colorWithRed:0.11 green:0.11 blue:0.12 alpha:1];
    searchRow.layer.cornerRadius = 12;
    self.qF = [[UITextField alloc] initWithFrame:CGRectMake(12, 5, cw - pad * 2 - 12 - 76, 30)];
    self.qF.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.qF.textColor = UIColor.whiteColor;
    self.qF.font = [self rF:14 w:UIFontWeightRegular];
    self.qF.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"Tìm class / field / method…" attributes:@{NSForegroundColorAttributeName: [UIColor.whiteColor colorWithAlphaComponent:0.45]}];
    self.qF.returnKeyType = UIReturnKeySearch;
    [self.qF addTarget:self action:@selector(sQ:) forControlEvents:UIControlEventEditingDidEndOnExit];
    [searchRow addSubview:self.qF];
    UIButton *qBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    qBtn.frame = CGRectMake(cw - pad * 2 - 64, 5, 52, 30);
    qBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    qBtn.layer.cornerRadius = 8;
    qBtn.backgroundColor = [self acc];
    [qBtn setTitle:@"Tìm" forState:UIControlStateNormal];
    qBtn.titleLabel.font = [self rF:14 w:UIFontWeightBold];
    [qBtn addTarget:self action:@selector(sQ:) forControlEvents:UIControlEventTouchUpInside];
    [searchRow addSubview:qBtn];
    [self.dTab addSubview:searchRow];
    self.lV = [[UITextView alloc] initWithFrame:CGRectMake(pad, logY, cw - pad * 2, logH)];
    self.lV.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.lV.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.35];
    self.lV.layer.cornerRadius = 14;
    self.lV.layer.borderColor = [UIColor.whiteColor colorWithAlphaComponent:0.12].CGColor;
    self.lV.layer.borderWidth = 1;
    self.lV.textColor = [self cfgColor:@"logTextColor" def:[UIColor colorWithRed:0.7 green:1.0 blue:0.7 alpha:1]];
    self.lV.font = [UIFont monospacedSystemFontOfSize:12.5 weight:UIFontWeightRegular];
    self.lV.editable = NO;
    self.lV.selectable = YES;
    self.lV.text = @"";
    [self.dTab addSubview:self.lV];

    self.pBar = [[UIProgressView alloc] initWithFrame:CGRectMake(pad, progY, cw - pad * 2, 4)];
    self.pBar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    self.pBar.progressTintColor = self.bC;
    self.pBar.trackTintColor = [UIColor colorWithWhite:1 alpha:0.15];
    self.pBar.progress = 0;
    [self.dTab addSubview:self.pBar];

    self.sLbl = [[UILabel alloc] initWithFrame:CGRectMake(pad, statusY, cw - pad * 2, 20)];
    self.sLbl.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    self.sLbl.font = [self rF:13 w:UIFontWeightRegular];
    self.sLbl.textColor = [UIColor.whiteColor colorWithAlphaComponent:0.8];
    self.sLbl.textAlignment = NSTextAlignmentCenter;
    self.sLbl.text = @"Đang chạy…";
    [self.dTab addSubview:self.sLbl];

    self.dBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.dBtn.autoresizingMask = UIViewAutoresizingFlexibleTopMargin;
    self.dBtn.layer.cornerRadius = 12;
    self.dBtn.backgroundColor = [self cfgColor:@"dumpButtonColor" def:[self acc]];
    [self.dBtn setTitle:[self cfgStr:@"dumpButtonTitle" def:@"Dump lại"] forState:UIControlStateNormal];
    self.dBtn.titleLabel.font = [self rF:16 w:UIFontWeightBold];
    [self.dBtn setImage:[UIImage systemImageNamed:@"arrow.clockwise"] forState:UIControlStateNormal];
    self.dBtn.tintColor = UIColor.whiteColor;
    self.dBtn.imageEdgeInsets = UIEdgeInsetsMake(0, -6, 0, 6);
    self.dBtn.titleEdgeInsets = UIEdgeInsetsMake(0, 6, 0, -6);
    [self.dBtn addTarget:self action:@selector(dA) forControlEvents:UIControlEventTouchUpInside];
    [self pressFX:self.dBtn];
    [self.dTab addSubview:self.dBtn];

    UIButton *deleteButton = [UIButton buttonWithType:UIButtonTypeCustom];
    deleteButton.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleLeftMargin;
    deleteButton.layer.cornerRadius = 12;
    deleteButton.backgroundColor = [self cfgColor:@"deleteButtonColor" def:[UIColor colorWithRed:0.9 green:0.28 blue:0.3 alpha:1]];
    [deleteButton setTitle:[self cfgStr:@"deleteButtonTitle" def:@"Xóa file"] forState:UIControlStateNormal];
    deleteButton.titleLabel.font = [self rF:16 w:UIFontWeightBold];
    [deleteButton setImage:[UIImage systemImageNamed:@"trash"] forState:UIControlStateNormal];
    deleteButton.tintColor = UIColor.whiteColor;
    deleteButton.imageEdgeInsets = UIEdgeInsetsMake(0, -6, 0, 6);
    deleteButton.titleEdgeInsets = UIEdgeInsetsMake(0, 6, 0, -6);
    [deleteButton addTarget:self action:@selector(dF) forControlEvents:UIControlEventTouchUpInside];
    [self pressFX:deleteButton];
    [self.dTab addSubview:deleteButton];

    UIButton *exportButton = [UIButton buttonWithType:UIButtonTypeCustom];
    exportButton.autoresizingMask = wide ? (UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleLeftMargin)
                                         : (UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin);
    exportButton.layer.cornerRadius = 12;
    exportButton.backgroundColor = [self cfgColor:@"exportButtonColor" def:[UIColor colorWithRed:0.13 green:0.77 blue:0.37 alpha:1]];
    [exportButton setTitle:[self cfgStr:@"exportButtonTitle" def:@"Xuất"] forState:UIControlStateNormal];
    exportButton.titleLabel.font = [self rF:16 w:UIFontWeightBold];
    [exportButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [exportButton setImage:[UIImage systemImageNamed:@"square.and.arrow.up"] forState:UIControlStateNormal];
    exportButton.tintColor = UIColor.whiteColor;
    exportButton.imageEdgeInsets = UIEdgeInsetsMake(0, -6, 0, 6);
    exportButton.titleEdgeInsets = UIEdgeInsetsMake(0, 6, 0, -6);
    [exportButton addTarget:self action:@selector(eF) forControlEvents:UIControlEventTouchUpInside];
    [self pressFX:exportButton];
    [self.dTab addSubview:exportButton];
    if (wide) {
        // Rong: 1 hang 3 nut.
        CGFloat bw3 = (cw - pad * 2 - 16) / 3;
        self.dBtn.frame = CGRectMake(pad, row1Y, bw3, 42);
        deleteButton.frame = CGRectMake(pad + bw3 + 8, row1Y, bw3, 42);
        exportButton.frame = CGRectMake(pad + 2 * bw3 + 16, row1Y, bw3, 42);
    } else {
        // Hep: 2 hang (2 + 1).
        CGFloat bw = (cw - pad * 2 - 8) / 2;
        self.dBtn.frame = CGRectMake(pad, row1Y, bw, 42);
        deleteButton.frame = CGRectMake(pad + bw + 8, row1Y, bw, 42);
        exportButton.frame = CGRectMake(pad, exportY, cw - pad * 2, 42);
    }
    [self.panel addSubview:self.dTab];

    // ---- Tab Cài đặt ----
    self.sTab = [[UIView alloc] initWithFrame:CGRectMake(contentX, contentY, cw, contentH)];
    self.sTab.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.sTab.hidden = YES;
    UIScrollView *setScroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 0, cw, contentH)];
    setScroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    // Dan hang toggle de lap day panel (panel cao -> hang cao hon + can giua).
    CGFloat fill = 1.0;
    if (contentH > 372) fill = MIN(1.4, contentH / 372.0);
    CGFloat rowH = 54 * fill;
    CGFloat totalH = 8 * (rowH + 8);
    CGFloat sy = (totalH < contentH) ? (contentH - totalH) / 2 : 0;
    NSArray *toggles = @[
        @[@"Tự động Dump", @"Chạy dump ngay khi mở app", @(self.dE), @1],
        @[@"Dump ObjC", @"Class / method ObjC theo image", @(self.dO), @2],
        @[@"Dump Symbols", @"Mach-O symtab (C / C++)", @(self.dSy), @3],
        @[@"Dump il2cpp", @"Xuất dump.cs (app Unity)", @(self.dI), @4],
        @[@"Xuất file gốc", @"global-metadata.dat + UnityFramework", @(self.dER), @5],
        @[@"Full offset", @"Cả system framework (file rất nặng)", @(self.dFu), @6],
        @[@"Xuất JSON + .h", @"offsets.json + NexusOffsets.h cho tool khác đọc", @(self.dJ), @7],
        @[@"So sánh lần trước", @"Báo offset thay đổi vào NexusDiff.txt", @(self.dDf), @8],
    ];
    for (NSArray *t in toggles) {
        UISwitch *sw = [UISwitch new];
        sw.on = [t[2] boolValue];
        sw.tag = [t[3] integerValue];
        [sw addTarget:self action:@selector(sC:) forControlEvents:UIControlEventValueChanged];
        UIView *row = [self tR:t[0] subtitle:t[1] sw:sw y:sy width:cw height:rowH];
        [setScroll addSubview:row];
        sy += rowH + 8;
    }
    setScroll.contentSize = CGSizeMake(cw, sy);
    [self.sTab addSubview:setScroll];
    [self.panel addSubview:self.sTab];

    // ---- Tab About ----
    self.aTab = [[UIView alloc] initWithFrame:CGRectMake(contentX, contentY, cw, contentH)];
    self.aTab.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.aTab.hidden = YES;
    UIScrollView *abScroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 0, cw, contentH)];
    abScroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    // Can giua noi dung About khi panel cao hon noi dung (khong de khoang trong lech).
    CGFloat ay = (contentH > 390) ? (contentH - 390) / 2 + 8 : 8;
    UIView *bigLogo = [self zL:72];
    bigLogo.center = CGPointMake(cw / 2, ay + 36);
    [abScroll addSubview:bigLogo];
    // Avatar GitHub cua tac gia (Gravatar, cache o tmp, loi -> hien logo Z).
    UIImageView *avatar = [[UIImageView alloc] initWithFrame:CGRectMake((cw - 72) / 2, ay, 72, 72)];
    avatar.layer.cornerRadius = 36;
    avatar.clipsToBounds = YES;
    avatar.contentMode = UIViewContentModeScaleAspectFill;
    [abScroll addSubview:avatar];
    [self loadAvatarInto:avatar];
    ay += 80;
    UILabel *abTitle = [[UILabel alloc] initWithFrame:CGRectMake(pad, ay, cw - pad * 2, 26)];
    abTitle.text = [self cfgStr:@"aboutTitle" def:@"Nexus Dump"];
    abTitle.font = [self rF:22 w:UIFontWeightBold];
    abTitle.textColor = UIColor.whiteColor;
    abTitle.textAlignment = NSTextAlignmentCenter;
    [abScroll addSubview:abTitle];
    ay += 28;
    UILabel *abVer = [[UILabel alloc] initWithFrame:CGRectMake(pad, ay, cw - pad * 2, 18)];
    abVer.text = [self cfgStr:@"aboutSubtitle" def:@"v4"];
    abVer.font = [self rF:13 w:UIFontWeightRegular];
    abVer.textColor = [UIColor.whiteColor colorWithAlphaComponent:0.65];
    abVer.textAlignment = NSTextAlignmentCenter;
    [abScroll addSubview:abVer];
    ay += 24;
    UILabel *abAuthor = [[UILabel alloc] initWithFrame:CGRectMake(pad, ay, cw - pad * 2, 20)];
    abAuthor.text = [self cfgStr:@"aboutAuthor" def:@"Phát triển bởi Hồ Đức Minh — NexusDev"];
    abAuthor.font = [self rF:14 w:UIFontWeightBold];
    abAuthor.textColor = UIColor.whiteColor;
    abAuthor.textAlignment = NSTextAlignmentCenter;
    [abScroll addSubview:abAuthor];
    ay += 32;
    UIView *div = [[UIView alloc] initWithFrame:CGRectMake(pad, ay, cw - pad * 2, 1)];
    div.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.15];
    [abScroll addSubview:div];
    ay += 12;
    NSDictionary *info = @{
        @"Ứng dụng": NSBundle.mainBundle.infoDictionary[@"CFBundleDisplayName"] ?: NSBundle.mainBundle.bundleIdentifier ?: @"?",
        @"Bundle ID": NSBundle.mainBundle.bundleIdentifier ?: @"?",
        @"Phiên bản": [NSString stringWithFormat:@"%@ (%@)",
                       NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] ?: @"?",
                       NSBundle.mainBundle.infoDictionary[@"CFBundleVersion"] ?: @"?"],
        @"Thiết bị": [NSString stringWithFormat:@"%@ • iOS %@", UIDevice.currentDevice.model, UIDevice.currentDevice.systemVersion],
        @"Dylib": @"NexusOffsetDump v4",
        @"GitHub": @"github.com/OpsNexusDev/FindOffsetUnity",
    };
    for (NSString *k in @[@"Ứng dụng", @"Bundle ID", @"Phiên bản", @"Thiết bị", @"Dylib"]) {
        UIView *row = [self iR:k value:info[k] y:ay width:cw];
        [abScroll addSubview:row];
        ay += 30;
    }
    ay += 4;
    // Nut link mau: Telegram (xanh) + GitHub (xam dam).
    CGFloat abw = (cw - pad * 2 - 8) / 2;
    UIButton *teleBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    teleBtn.frame = CGRectMake(pad, ay, abw, 44);
    teleBtn.layer.cornerRadius = 12;
    teleBtn.backgroundColor = [self cfgColor:@"telegramButtonColor" def:[UIColor colorWithRed:0.18 green:0.48 blue:1.0 alpha:1]];
    [teleBtn setTitle:[self cfgStr:@"telegramTitle" def:@"Telegram"] forState:UIControlStateNormal];
    teleBtn.titleLabel.font = [self rF:16 w:UIFontWeightBold];
    [teleBtn setImage:[UIImage systemImageNamed:@"paperplane"] forState:UIControlStateNormal];
    teleBtn.tintColor = UIColor.whiteColor;
    teleBtn.imageEdgeInsets = UIEdgeInsetsMake(0, -6, 0, 6);
    teleBtn.titleEdgeInsets = UIEdgeInsetsMake(0, 6, 0, -6);
    teleBtn.tag = 101;
    [teleBtn addTarget:self action:@selector(openLink:) forControlEvents:UIControlEventTouchUpInside];
    [self pressFX:teleBtn];
    [abScroll addSubview:teleBtn];
    UIButton *ghBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    ghBtn.frame = CGRectMake(pad + abw + 8, ay, abw, 44);
    ghBtn.layer.cornerRadius = 12;
    ghBtn.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    [ghBtn setTitle:[self cfgStr:@"githubTitle" def:@"GitHub"] forState:UIControlStateNormal];
    ghBtn.titleLabel.font = [self rF:16 w:UIFontWeightBold];
    [ghBtn setImage:[UIImage systemImageNamed:@"link"] forState:UIControlStateNormal];
    ghBtn.tintColor = UIColor.whiteColor;
    ghBtn.imageEdgeInsets = UIEdgeInsetsMake(0, -6, 0, 6);
    ghBtn.titleEdgeInsets = UIEdgeInsetsMake(0, 6, 0, -6);
    ghBtn.tag = 100;
    [ghBtn addTarget:self action:@selector(openLink:) forControlEvents:UIControlEventTouchUpInside];
    [self pressFX:ghBtn];
    [abScroll addSubview:ghBtn];
    ay += 52;
    abScroll.contentSize = CGSizeMake(cw, ay);
    [self.aTab addSubview:abScroll];
    [self.panel addSubview:self.aTab];
}

- (UIView *)tR:(NSString *)title subtitle:(NSString *)sub sw:(UISwitch *)sw y:(CGFloat)y width:(CGFloat)w height:(CGFloat)h {
    CGFloat pad = 16;
    UIView *row = [[UIView alloc] initWithFrame:CGRectMake(pad, y, w - pad * 2, h)];
    row.backgroundColor = [UIColor colorWithRed:0.11 green:0.11 blue:0.12 alpha:1];
    row.layer.cornerRadius = 12;
    UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(16, (h - 22) / 2, w - pad * 2 - 91, 22)];
    t.text = title; t.font = [self rF:17 w:UIFontWeightSemibold]; t.textColor = UIColor.whiteColor;
    [row addSubview:t];
    sw.frame = CGRectMake(w - pad * 2 - 51 - 16, (h - 31) / 2, 51, 31);
    sw.onTintColor = [UIColor colorWithRed:0.13 green:0.77 blue:0.37 alpha:1];
    [row addSubview:sw];
    [self.allSwitches addObject:sw];
    return row;
}

- (UIView *)iR:(NSString *)key value:(NSString *)value y:(CGFloat)y width:(CGFloat)w {
    CGFloat pad = 16;
    UIView *row = [[UIView alloc] initWithFrame:CGRectMake(pad, y, w - pad * 2, 26)];
    UILabel *k = [[UILabel alloc] initWithFrame:CGRectMake(0, 3, 92, 18)];
    k.text = key; k.font = [self rF:13 w:UIFontWeightRegular]; k.textColor = [UIColor.whiteColor colorWithAlphaComponent:0.55];
    [row addSubview:k];
    UILabel *v = [[UILabel alloc] initWithFrame:CGRectMake(96, 3, w - pad * 2 - 96, 18)];
    v.text = value; v.font = [self rF:13 w:UIFontWeightBold]; v.textColor = UIColor.whiteColor;
    v.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [row addSubview:v];
    return row;
}

// Hang info bam duoc (GitHub / Telegram) — tag 100 GitHub, 101 Telegram.
- (void)openLink:(UIButton *)b {
    NSString *url = (b.tag == 101) ? @"https://t.me/zheevipv1" : @"https://github.com/OpsNexusDev/FindOffsetUnity";
    NSURL *u = [NSURL URLWithString:url];
    if (u) [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];
}

// Tai avatar GitHub (Gravatar) vao UIImageView, cache o tmp.
// Nut noi = avatar user (doc tu cache; chua co thi de tron den, tai xong se cap nhat).
- (void)setFloatAvatar {
    if (!self.fB) return;
    NSData *cached = [NSData dataWithContentsOfFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"nexus-avatar.png"]];
    UIImage *img = cached ? [UIImage imageWithData:cached] : nil;
    if (!img) return;
    [self.fB setImage:img forState:UIControlStateNormal];
    self.fB.imageView.contentMode = UIViewContentModeScaleAspectFill;
    self.fB.imageView.clipsToBounds = YES;
}

// Tai avatar som (goi ngay tu st, truoc bP) de nut noi hien avatar cang som cang tot.
- (void)prefetchAvatar {
    NSString *cache = [NSTemporaryDirectory() stringByAppendingPathComponent:@"nexus-avatar.png"];
    if ([NSData dataWithContentsOfFile:cache]) return; // da co cache
    if (self.avatarDownloading) return;
    self.avatarDownloading = YES;
    NSURL *url = [NSURL URLWithString:[self cfgStr:@"avatarURL" def:@"https://www.gravatar.com/avatar/82eee8057a6aba3e195c07f5826b28a75170a92aff88abfc7407f2a04d20d8e2?s=240"]];
    if (!url) { self.avatarDownloading = NO; return; }
    [[NSURLSession.sharedSession dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        self.avatarDownloading = NO;
        if (!data || err) return;
        UIImage *img = [UIImage imageWithData:data];
        if (!img) return;
        [data writeToFile:cache atomically:YES];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self setFloatAvatar];
            if (self.aboutAvatarView) self.aboutAvatarView.image = img;
        });
    }] resume];
}

- (void)loadAvatarInto:(UIImageView *)iv {
    NSString *cache = [NSTemporaryDirectory() stringByAppendingPathComponent:@"nexus-avatar.png"];
    NSData *cached = [NSData dataWithContentsOfFile:cache];
    if (cached) { UIImage *img = [UIImage imageWithData:cached]; if (img) { iv.image = img; return; } }
    self.aboutAvatarView = iv;
    [self prefetchAvatar];
}

// Hieu ung morph cho icon: nay 1 cai (pop) + nhip morph lien tuc (scale nhe, lap lai).
// Hieu ung nhan nut: cham -> thu nho 0.95, tha -> tro ve 1.0.
- (void)btnDown:(UIButton *)b { [UIView animateWithDuration:0.1 animations:^{ b.transform = CGAffineTransformMakeScale(0.95, 0.95); }]; }
- (void)btnUp:(UIButton *)b { [UIView animateWithDuration:0.15 animations:^{ b.transform = CGAffineTransformIdentity; }]; }
- (void)pressFX:(UIButton *)b {
    [b addTarget:self action:@selector(btnDown:) forControlEvents:UIControlEventTouchDown];
    [b addTarget:self action:@selector(btnUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
}

- (void)morphPop:(UIView *)v delay:(CGFloat)dl {
    v.transform = CGAffineTransformMakeScale(0.5, 0.5);
    [UIView animateWithDuration:0.45 delay:dl usingSpringWithDamping:0.6 initialSpringVelocity:0.8 options:0 animations:^{
        v.transform = CGAffineTransformIdentity;
    } completion:nil];
}
- (void)morphPulse:(UIView *)v {
    [v.layer removeAnimationForKey:@"morph"];
    CABasicAnimation *s = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    s.fromValue = @(1.0); s.toValue = @(1.15); s.duration = 0.9;
    s.autoreverses = YES; s.repeatCount = HUGE_VALF;
    s.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [v.layer addAnimation:s forKey:@"morph"];
}
- (void)morphStop:(UIView *)v { [v.layer removeAnimationForKey:@"morph"]; }
- (UIImageView *)sideIconAt:(NSInteger)idx {
    if (idx < 0 || idx >= self.sideButtons.count) return nil;
    for (UIView *v in self.sideButtons[idx].subviews) {
        if ([v isKindOfClass:[UIImageView class]]) return (UIImageView *)v;
    }
    return nil;
}
- (NSInteger)selectedTabIndex {
    return self.dTab.hidden ? (self.sTab.hidden ? 2 : 1) : 0;
}

- (void)updateSideButtons {
    for (UIButton *b in self.sideButtons) {
        BOOL sel = (b.tag == (self.dTab.hidden ? (self.sTab.hidden ? 2 : 1) : 0));
        // Kieu panel mau: tab chon -> icon + nhan mau cam, khong nen xanh; tab khac -> xam.
        b.backgroundColor = UIColor.clearColor;
        for (UIView *v in b.subviews) {
            if ([v isKindOfClass:[UIImageView class]]) ((UIImageView *)v).tintColor = sel ? [self acc] : [UIColor colorWithWhite:0.6 alpha:1];
            if ([v isKindOfClass:[UILabel class]]) ((UILabel *)v).textColor = sel ? [self acc] : [UIColor colorWithWhite:0.6 alpha:1];
        }
    }
}

- (void)sideTap:(UIButton *)b {
    NSInteger i = b.tag;
    self.dTab.hidden = (i != 0);
    self.sTab.hidden = (i != 1);
    self.aTab.hidden = (i != 2);
    [self updateSideButtons];
    // Doi tieu de thanh tren theo tab (kieu panel mau).
    NSArray *tabNames = @[@"DUMP", @"CÀI ĐẶT", @"ABOUT"];
    NSArray *tabIcons = @[@"arrow.down.to.line", @"gearshape", @"info.circle"];
    self.tabTitleLabel.text = tabNames[i];
    self.tabTitleIcon.image = [UIImage systemImageNamed:tabIcons[i]];
    UIView *show = (i == 0) ? self.dTab : (i == 1) ? self.sTab : self.aTab;
    show.alpha = 0;
    [UIView animateWithDuration:0.25 animations:^{ show.alpha = 1; }];
    // Morph: dung nhip o icon cu, nay icon moi roi chay nhip morph lien tuc.
    for (NSInteger k = 0; k < 3; k++) [self morphStop:[self sideIconAt:k]];
    UIImageView *icon = [self sideIconAt:i];
    if (icon) {
        [self morphPop:icon delay:0];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self morphPulse:icon];
        });
    }
}

- (void)sC:(UISwitch *)sw {
    switch (sw.tag) {
        case 1:
            self.dE = sw.on;
            // Tat Tu dong Dump giua chung -> huy luon dump dang chay.
            if (!sw.on && self.dmp) {
                self.dmpCancel = YES;
                gNexusCancelFlag = YES;
                [self lg:@"Đã hủy dump đang chạy (Tự động Dump: TẮT)"];
            }
            // Bat Tu dong Dump -> chay dump ngay (khong can doi mo lai app).
            if (sw.on && !self.dmp) [self sD];
            break;
        case 2: self.dO = sw.on; break;
        case 3: self.dSy = sw.on; break;
        case 4: self.dI = sw.on; break;
        case 5: self.dER = sw.on; break;
        case 6: self.dFu = sw.on; break;
        case 7: self.dJ = sw.on; break;
        case 8: self.dDf = sw.on; break;
    }
    [self sSv];
    // Dong bo switch cung chuc nang o tab kia (Dump <-> Cai dat).
    for (UISwitch *other in self.allSwitches) {
        if (other != sw && other.tag == sw.tag) other.on = sw.on;
    }
}

// Tim offset theo ten class/field/method trong offsets.map (tu dump.cs gan nhat),
// in ket qua thang vao log. Quet streaming nen file lon van nhe.
- (void)sQ:(id)sender {
    [self.qF resignFirstResponder];
    NSString *q = [self.qF.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (q.length == 0) return;
    NSString *mapPath = [[self dD] stringByAppendingPathComponent:zStr(kS38, sizeof(kS38))];
    if (![[NSFileManager defaultManager] fileExistsAtPath:mapPath]) {
        [self lg:@"🔎 Chưa có dữ liệu offset — hãy Dump trước (cần bật Dump il2cpp)"];
        return;
    }
    [self lg:@"🔎 Tìm \"%@\"…", q];
    NSString *needle = q.lowercaseString;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        __block long found = 0;
        __block BOOL capped = NO;
        zEachLine(mapPath, ^(NSString *line, BOOL *stop) {
            if ([line.lowercaseString containsString:needle]) {
                if (found < 100) [self lg:@"  %@", [line stringByReplacingOccurrencesOfString:@"=" withString:@" = "]];
                found++;
                if (found >= 1000) { capped = YES; *stop = YES; }
            }
        });
        if (capped) [self lg:@"🔎 Rất nhiều kết quả — hãy gõ cụ thể hơn (chỉ hiện 100 dòng đầu)"];
        else [self lg:@"🔎 %ld kết quả cho \"%@\"", found, q];
    });
}

- (void)dPn:(UIPanGestureRecognizer *)pan {
    CGPoint t = [pan translationInView:self.fW];
    CGPoint c = self.panel.center;
    c.x += t.x; c.y += t.y;
    CGRect b = self.fW.bounds;
    CGFloat m = 60;
    CGFloat hw = self.panel.bounds.size.width / 2, hh = self.panel.bounds.size.height / 2;
    c.x = MAX(hw - (self.panel.bounds.size.width - m), MIN(b.size.width - hw + (self.panel.bounds.size.width - m), c.x));
    c.y = MAX(hh - (self.panel.bounds.size.height - m), MIN(b.size.height - hh + (self.panel.bounds.size.height - m), c.y));
    self.panel.center = c;
    [pan setTranslation:CGPointZero inView:self.fW];
}

// Chỉ kéo panel khi chạm vào tay cầm mà không trúng nút Đóng.
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (![g isKindOfClass:[UIPanGestureRecognizer class]]) return YES;
    CGPoint p = [g locationInView:g.view];
    UIView *hit = [g.view hitTest:p withEvent:nil];
    while (hit) {
        if ([hit isKindOfClass:[UIControl class]]) return NO;
        hit = hit.superview;
    }
    return YES;
}

- (void)dA {
    if (self.dmp) { [self lg:@"Dump đang chạy, đợi xong đã"]; return; }
    dispatch_async(dispatch_get_main_queue(), ^{ self.lV.text = @""; });
    @synchronized(self) { [self.logBuf setString:@""]; }
    [self sD];
}

- (void)endBgTask {
    if (self.bgTask != UIBackgroundTaskInvalid) {
        [UIApplication.sharedApplication endBackgroundTask:self.bgTask];
        self.bgTask = UIBackgroundTaskInvalid;
    }
}

- (void)sD {
    if (self.dmp) return;
    self.dmp = YES;
    self.dmpCancel = NO;
    gNexusCancelFlag = NO;
    self.iDone = NO;
    self.csFailed = NO;
    // Xin background task: an panel / app ra nen van dump tiep (iOS cho them gio, het gio thi tam dung).
    self.bgTask = [UIApplication.sharedApplication beginBackgroundTaskWithExpirationHandler:^{
        [self endBgTask];
    }];
    [self sS:@"Đang chạy…"];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_BACKGROUND, 0), ^{
        @try {
            for (int attempt = 0; attempt < 5; attempt++) {
                if (attempt > 0) [self lg:@"il2cpp chưa sẵn, thử lại lần %d…", attempt + 1];
                [self rD];
                if (self.iDone) break;
                if (self.dmpCancel) break;
                if (attempt < 4) [NSThread sleepForTimeInterval:2.0];
            }
            if (self.dmpCancel) [self sS:@"Đã hủy"];
            else if (self.csFailed || !self.iDone) [self sSErr:@"Lỗi: Không lấy được dump.cs"];
            else [self sS:@"Xong!"];
        } @catch (NSException *e) {
            [self lg:@"Lỗi: %@", e];
            [self sS:@"Lỗi"];
        }
        self.dmp = NO;
        [self endBgTask];
    });
}

- (NSString *)dD {
    return NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
}

// Dump dump.cs tu metadata (khong can il2cpp API). Thu Path #1 (header scan),
// Path #2 (MetaReg-first + backward header search), Path #3 (runtime structures).
// Tra YES neu 1 path thanh cong.
// Phan metadata/il2cpp tach sang file rieng (cung 1 TU, de moi file < 128KB push duoc).
#include "NexusMetadataDump.m"

- (void)rD {
    @autoreleasepool {
        g_fullOffset = self.dFu;
        [self sP:0];
        long skippedObjC = 0, badIl2cpp = 0;
        uint32_t imgCount = _dyld_image_count();
        NSString *exePath = [NSString stringWithUTF8String:_dyld_get_image_name(0) ?: ""];
        [self lg:@"Bắt đầu dump: %@", NSBundle.mainBundle.bundleIdentifier ?: @"?"];
        [self lg:@"Executable: %@", exePath];
        [self lg:@"Đã load %u image", imgCount];
        zBIC(imgCount);
        zBBF(NSBundle.mainBundle.bundlePath, imgCount);

        // ---- NexusOffsets.txt: images + ObjC + Mach-O symbols + metadata ----
        NSString *offsetsPath = [[self dD] stringByAppendingPathComponent:zStr(kS21, sizeof(kS21))];
        ZWriter outW; zWriterOpen(&outW, offsetsPath);
        if (!outW.useFile) [self lg:@"NexusOffsets: fallback bo nho"];
        zAppendStr(&outW, @"# ZDC v4\n# bundle: %@\n# executable: %@\n# offset = address - base cua image chua no (khong phu thuoc ASLR)\n",
                          NSBundle.mainBundle.bundleIdentifier ?: @"?", exePath);
        zAppendStr(&outW, @"# --- loaded images (framework + binary) ---\n");
        for (uint32_t i = 0; i < imgCount; i++) {
            uintptr_t b = 0, e = 0;
            zIR(i, &b, &e);
            const char *name = _dyld_get_image_name(i);
            zAppendStr(&outW, @"# [%u] base=0x%lx size=0x%lx %s\n", i,
                              (unsigned long)b, (unsigned long)(e - b), name ? name : "?");
        }

        // ObjC theo image.
        zAppendStr(&outW, @"\n# --- ObjC per-image (%@) ---\n", g_fullOffset ? @"full: ca image" : @"chi image trong app bundle");
        NSMutableArray<NSMutableString *> *perImage = [NSMutableArray array];
        for (uint32_t i = 0; i < imgCount; i++) [perImage addObject:[NSMutableString string]];
        long totalObjCClasses = 0, totalObjCMethods = 0;
        int clsCount = self.dO ? objc_getClassList(NULL, 0) : 0;
        if (clsCount > 0) {
            __unsafe_unretained Class *classes = (__unsafe_unretained Class *)malloc(sizeof(Class) * (size_t)clsCount);
            clsCount = objc_getClassList(classes, clsCount);
            qsort(classes, (size_t)clsCount, sizeof(Class), cCN);
            for (int ci = 0; ci < clsCount; ci++) {
                if (self.dmpCancel) break;
                if (ci % 500 == 0) {
                    [self lg:@"ObjC: %d/%d class…", ci, clsCount];
                    [self sP:0.05f + 0.40f * (float)ci / (float)(clsCount > 0 ? clsCount : 1)];
                    usleep(2000); // nhuong CPU cho game
                }
                Class cls = classes[ci];
                const char *clsName = class_getName(cls);
                if (!clsName) continue;
                NSMutableDictionary<NSNumber *, NSMutableString *> *buckets = [NSMutableDictionary dictionary];
                long methodsInClass = 0;
                for (int pass = 0; pass < 2; pass++) {
                    Class target = (pass == 0) ? cls : object_getClass(cls);
                    if (!target) continue;
                    unsigned int mcount = 0;
                    Method *methods = class_copyMethodList(target, &mcount);
                    if (!methods) continue;
                    qsort(methods, mcount, sizeof(Method), cMN);
                    for (unsigned int mi = 0; mi < mcount; mi++) {
                        uintptr_t addr = (uintptr_t)method_getImplementation(methods[mi]);
                        int img = zIC(addr, imgCount);
                        if (img < 0) { skippedObjC++; continue; }
                        if (g_imgInBundle && !g_imgInBundle[img]) continue; // bo method cua system framework
                        uintptr_t b = 0, e = 0;
                        zIR((uint32_t)img, &b, &e);
                        const char *sel = sel_getName(method_getName(methods[mi]));
                        const char *type = method_getTypeEncoding(methods[mi]);
                        NSMutableString *buf = buckets[@(img)];
                        if (!buf) { buf = [NSMutableString string]; buckets[@(img)] = buf; }
                        [buf appendFormat:@"[%s] %c%s | %s | IMP=0x%lx | offset=0x%lx\n",
                                          clsName, (pass == 0 ? '-' : '+'), sel ? sel : "?",
                                          type ? type : "?",
                                          (unsigned long)addr, (unsigned long)(addr - b)];
                        methodsInClass++;
                    }
                    free(methods);
                }
                if (buckets.count == 0) continue;
                totalObjCClasses++;
                totalObjCMethods += methodsInClass;
                for (NSNumber *imgKey in buckets) {
                    [perImage[imgKey.intValue] appendString:buckets[imgKey]];
                }
                unsigned int icount = 0;
                Ivar *ivars = class_copyIvarList(cls, &icount);
                if (ivars && icount > 0) {
                    NSNumber *firstImg = buckets.allKeys.firstObject;
                    if (firstImg) {
                        NSMutableString *dst = perImage[firstImg.intValue];
                        for (unsigned int ii = 0; ii < icount; ii++) {
                            [dst appendFormat:@"[%s] ivar %s (%s) | offset=0x%lx\n",
                                              clsName,
                                              ivar_getName(ivars[ii]) ?: "?",
                                              ivar_getTypeEncoding(ivars[ii]) ?: "?",
                                              (unsigned long)ivar_getOffset(ivars[ii])];
                        }
                    }
                    free(ivars);
                }
            }
            free(classes);
        }
        for (uint32_t i = 0; i < imgCount; i++) {
            NSMutableString *buf = perImage[i];
            if (buf.length == 0) continue;
            const char *name = _dyld_get_image_name(i);
            zAppendStr(&outW, @"\n## image [%u] %s\n", i, name ? name : "?");
            zAppendObj(&outW, buf);
        }
        zAppendStr(&outW, @"# ObjC: %ld classes, %ld methods\n", totalObjCClasses, totalObjCMethods);
        if (self.dO) [self lg:@"ObjC xong: %ld classes, %ld methods", totalObjCClasses, totalObjCMethods];
        else [self lg:@"ObjC: TẮT (theo cài đặt)"];
        [self sP:0.45f];
        if (self.dmpCancel) { [self lg:@"Đã hủy dump"]; return; }

        // Mach-O symbols (C/C++) — mac dinh chi app bundle, Full offset = ca image.
        zAppendStr(&outW, @"\n# --- Mach-O symbols (C/C++) - %@ ---\n", g_fullOffset ? @"ca image" : @"image trong app bundle");
        NSString *bundlePath = NSBundle.mainBundle.bundlePath;
        if (!self.dSy) [self lg:@"Symbols: TẮT (theo cài đặt)"];
        for (uint32_t ii = 0; ii < imgCount && self.dSy; ii++) {
            if (self.dmpCancel) break;
            if (ii % 20 == 0) usleep(2000); // nhuong CPU cho game
            [self sP:0.45f + 0.15f * (float)ii / (float)(imgCount > 0 ? imgCount : 1)];
            const char *imgNameC = _dyld_get_image_name(ii);
            if (!imgNameC) continue;
            NSString *imgPath = [NSString stringWithUTF8String:imgNameC];
            if (!g_fullOffset && ![imgPath hasPrefix:bundlePath]) continue;
            const struct mach_header_64 *mh2 = (const struct mach_header_64 *)_dyld_get_image_header(ii);
            if (!mh2) continue;
            intptr_t slide2 = _dyld_get_image_vmaddr_slide(ii);
            uint64_t textVmaddr = 0, linkVmaddr = 0, linkFileoff = 0, linkFilesize = 0;
            uint32_t symoff = 0, nsyms = 0, stroff = 0, strsize = 0;
            NSMutableArray<NSString *> *sectNames = [NSMutableArray array];
            const struct load_command *lc2 = (const struct load_command *)((const char *)mh2 + sizeof(struct mach_header_64));
            for (uint32_t k = 0; k < mh2->ncmds; k++) {
                if (lc2->cmd == LC_SEGMENT_64) {
                    const struct segment_command_64 *seg = (const struct segment_command_64 *)lc2;
                    if (strncmp(seg->segname, "__TEXT", 6) == 0) textVmaddr = seg->vmaddr;
                    if (strncmp(seg->segname, "__LINKEDIT", 10) == 0) {
                        linkVmaddr = seg->vmaddr; linkFileoff = seg->fileoff; linkFilesize = seg->filesize;
                    }
                    const struct section_64 *sec = (const struct section_64 *)((const char *)seg + sizeof(struct segment_command_64));
                    for (uint32_t s = 0; s < seg->nsects; s++) {
                        char buf[33]; memset(buf, 0, sizeof(buf));
                        memcpy(buf, sec[s].segname, 16); memcpy(buf + 17, sec[s].sectname, 16);
                        [sectNames addObject:[NSString stringWithUTF8String:buf]];
                    }
                } else if (lc2->cmd == LC_SYMTAB) {
                    const struct symtab_command *sc = (const struct symtab_command *)lc2;
                    symoff = sc->symoff; nsyms = sc->nsyms; stroff = sc->stroff; strsize = sc->strsize;
                }
                lc2 = (const struct load_command *)((const char *)lc2 + lc2->cmdsize);
            }
            if (nsyms == 0 || linkFilesize == 0) {
                zAppendStr(&outW, @"\n## symtab [%u] %@ (khong co symbol table - co the da strip)\n", ii, imgPath);
                continue;
            }
            if (symoff < linkFileoff || (uint64_t)symoff + (uint64_t)nsyms * sizeof(struct nlist_64) > linkFileoff + linkFilesize ||
                stroff < linkFileoff || (uint64_t)stroff + strsize > linkFileoff + linkFilesize) {
                zAppendStr(&outW, @"\n## symtab [%u] %@ (symtab ngoai vung __LINKEDIT, bo qua)\n", ii, imgPath);
                continue;
            }
            uintptr_t linkBase = (uintptr_t)(linkVmaddr + (uint64_t)slide2);
            const struct nlist_64 *syms = (const struct nlist_64 *)(linkBase + (symoff - linkFileoff));
            const char *strtab = (const char *)(linkBase + (stroff - linkFileoff));
            zAppendStr(&outW, @"\n## symtab [%u] %@ (%u symbols)\n", ii, imgPath, nsyms);
            if (ii % 50 == 0) [self lg:@"Symbol %@: %u symbols", imgPath.lastPathComponent, nsyms]; // log thua (50 image/lan) de khoi nghet UI
            long keptSyms = 0;
            for (uint32_t si = 0; si < nsyms; si++) {
                const struct nlist_64 *sym = &syms[si];
                uint8_t t = sym->n_type;
                if (t & N_STAB) continue;
                if ((t & N_TYPE) != N_SECT) continue;
                if (sym->n_un.n_strx >= strsize) continue;
                const char *name = strtab + sym->n_un.n_strx;
                if (!name || !*name) continue;
                NSString *sect = @"?";
                if (sym->n_sect >= 1 && sym->n_sect <= sectNames.count) sect = sectNames[sym->n_sect - 1];
                zAppendStr(&outW, @"  %s | sect=%@ | n_value=0x%llx | offset=0x%llx\n",
                                  name, sect,
                                  (unsigned long long)sym->n_value,
                                  (unsigned long long)(sym->n_value - textVmaddr));
                keptSyms++;
                if (keptSyms % 20000 == 0) { [self lg:@"  symbol %@", imgPath.lastPathComponent]; usleep(1000); }
            }
            zAppendStr(&outW, @"# symtab [%u]: %ld symbols dinh nghia\n", ii, keptSyms);
        }

        // Metadata file.
        [self sP:0.60f];
        if (self.dmpCancel) { [self lg:@"Đã hủy dump"]; return; }
        zAppendStr(&outW, @"\n# --- metadata (global-metadata.dat) ---\n");
        NSString *metaPath = nil;
        NSArray<NSString *> *candidates = @[
            [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:zStr(kS24, sizeof(kS24))],
            [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:zStr(kS25, sizeof(kS25))],
        ];
        NSString *frameworksDir = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"Frameworks"];
        NSArray *fw = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:frameworksDir error:nil];
        NSMutableArray *allCandidates = [candidates mutableCopy];
        for (NSString *f in fw ?: @[]) {
            if ([f containsString:@"Unity"]) {
                [allCandidates addObject:[frameworksDir stringByAppendingPathComponent:[f stringByAppendingPathComponent:zStr(kS24, sizeof(kS24))]]];
            }
        }
        NSFileManager *fm = [NSFileManager defaultManager];
        NSDirectoryEnumerator *en = [fm enumeratorAtPath:NSBundle.mainBundle.bundlePath];
        int depthGuard = 0;
        for (NSString *p in en) {
            if (++depthGuard > 20000) break;
            if ([p.lastPathComponent isEqualToString:zStr(kS22, sizeof(kS22))]) {
                [allCandidates addObject:[NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:p]];
                break;
            }
        }
        for (NSString *c in allCandidates) {
            if ([fm fileExistsAtPath:c]) { metaPath = c; break; }
        }
        if (metaPath) {
            NSDictionary *attrs = [fm attributesOfItemAtPath:metaPath error:nil];
            unsigned long long fsize = [attrs[NSFileSize] unsignedLongLongValue];
            zAppendStr(&outW, @"# path: %@\n# size: %llu bytes\n", metaPath, fsize);
            NSData *head = [NSData dataWithContentsOfFile:metaPath options:NSDataReadingMappedIfSafe error:nil];
            if (head.length >= 64) {
                const uint32_t *u32 = (const uint32_t *)head.bytes;
                zAppendStr(&outW, @"# sanity: 0x%x (mong doi 0xfab11baf)\n# metadata version: %u\n", u32[0], u32[1]);
                zAppendStr(&outW, @"# stringLiteralCount: %u, stringCount: %u\n", u32[3], u32[7]);
            }
            [self lg:@"Metadata: %@ (%llu bytes)", metaPath.lastPathComponent, fsize];
        } else {
            zAppendStr(&outW, @"# khong tim thay global-metadata.dat\n");
            [self lg:@"Không tìm thấy global-metadata.dat"];
        }

        // Export file goc cho Il2CppDumper tren PC: global-metadata.dat + binary UnityFramework.
        if (!self.dER) [self lg:@"Xuất file gốc: TẮT (theo cài đặt)"];
        if (self.dER && metaPath) {
            NSString *metaDest = [[self dD] stringByAppendingPathComponent:zStr(kS22, sizeof(kS22))];
            [fm removeItemAtPath:metaDest error:nil];
            NSError *copyErr = nil;
            if ([fm copyItemAtPath:metaPath toPath:metaDest error:&copyErr]) {
                [self lg:@"Đã xuất global-metadata.dat -> Documents"];
            } else {
                [self lg:@"Copy global-metadata.dat lỗi: %@", copyErr];
            }
        }
        NSString *ufPath = nil;
        NSString *ufDirect = [frameworksDir stringByAppendingPathComponent:zStr(kS26, sizeof(kS26))];
        if ([fm fileExistsAtPath:ufDirect]) {
            ufPath = ufDirect;
        } else {
            NSDirectoryEnumerator *ufe = [fm enumeratorAtPath:frameworksDir];
            int ufGuard = 0;
            for (NSString *p in ufe) {
                if (++ufGuard > 5000) break;
                if ([p.lastPathComponent isEqualToString:zStr(kS23, sizeof(kS23))]) {
                    ufPath = [frameworksDir stringByAppendingPathComponent:p];
                    break;
                }
            }
        }
        if (self.dER && ufPath) {
            NSString *ufDest = [[self dD] stringByAppendingPathComponent:zStr(kS23, sizeof(kS23))];
            [fm removeItemAtPath:ufDest error:nil];
            NSError *ufErr = nil;
            if ([fm copyItemAtPath:ufPath toPath:ufDest error:&ufErr]) {
                unsigned long long usz = [[fm attributesOfItemAtPath:ufDest error:nil][NSFileSize] unsignedLongLongValue];
                [self lg:@"Đã xuất UnityFramework (%llu bytes) -> Documents", usz];
            } else {
                [self lg:@"Copy UnityFramework lỗi: %@", ufErr];
            }
        } else {
            [self lg:@"Không tìm thấy UnityFramework binary"];
        }

        [self sP:0.65f];
        if (self.dmpCancel) { [self lg:@"Đã hủy dump"]; zWriterClose(&outW, offsetsPath, NULL); [[NSFileManager defaultManager] removeItemAtPath:offsetsPath error:nil]; return; }
        NSError *err = nil;
        if (!zWriterClose(&outW, offsetsPath, &err)) [self lg:@"Ghi NexusOffsets.txt lỗi: %@", err];
        else [self lg:@"Đã xuất NexusOffsets.txt"];

        // ---- dump.cs (il2cpp, kiểu Il2CppDumper) ----
        NSString *csPath = [[self dD] stringByAppendingPathComponent:zStr(kS20, sizeof(kS20))];
        ZWriter csW; zWriterOpen(&csW, csPath);
        if (!csW.useFile) [self lg:@"dump.cs: fallback bo nho"];
        zAppendStr(&csW, @"// Dumped by ZDC\n// Bundle: %@\n// Date: %@\n// RVA = offset (VA - imageBase)\n\n",
                         NSBundle.mainBundle.bundleIdentifier ?: @"?", [NSDate date]);
        FnDomainGet domainGet = NULL;
        // Thu lai tim API il2cpp (il2cpp co the load muon, vd AoV) - khong bo cuoc ngay.
        for (int tries = 0; tries < 5 && !domainGet && !self.dmpCancel; tries++) {
            domainGet = (FnDomainGet)zSym(zChr(kS00, sizeof(kS00)));
            if (!domainGet && tries < 4) [NSThread sleepForTimeInterval:2.0];
        }
        if (!self.dI) {
            zAppendStr(&csW, @"// il2cpp: tat theo cai dat\n");
            [self lg:@"il2cpp: TẮT (theo cài đặt)"];
            self.iDone = YES;
        } else if (!domainGet) {
            // Khong co API (game strip symbol, vd AoV) -> dump tu metadata trong bo nho.
            if (![self dumpCsFromMetadata:&csW imgCount:imgCount badIl2cpp:&badIl2cpp]) {
                zAppendStr(&csW, @"// Khong phai app Unity (khong co domain API, khong co metadata)\n");
                [self lg:@"Không phải app Unity — dump.cs chỉ có header"];
                self.csFailed = YES;
            }
            self.iDone = YES;
        } else {
            [self lg:@"il2cpp: dung API"];
            Il2CppDomain *domain = domainGet();
            if (!domain) {
                zAppendStr(&csW, @"// il2cpp chua khoi tao\n");
                [self lg:@"il2cpp chưa khởi tạo"];
            } else {
                FnDomainAssemblies assembliesFn = (FnDomainAssemblies)zSym(zChr(kS01, sizeof(kS01)));
                FnAssemblyImage assemblyImage = (FnAssemblyImage)zSym(zChr(kS02, sizeof(kS02)));
                FnImageName imageName = (FnImageName)zSym(zChr(kS03, sizeof(kS03)));
                FnImageClassCount classCountFn = (FnImageClassCount)zSym(zChr(kS04, sizeof(kS04)));
                FnImageGetClass getClass = (FnImageGetClass)zSym(zChr(kS05, sizeof(kS05)));
                FnClassMethods classMethods = (FnClassMethods)zSym(zChr(kS06, sizeof(kS06)));
                FnClassFields classFields = (FnClassFields)zSym(zChr(kS07, sizeof(kS07)));
                FnClassName className = (FnClassName)zSym(zChr(kS08, sizeof(kS08)));
                FnClassNamespace classNs = (FnClassNamespace)zSym(zChr(kS09, sizeof(kS09)));
                FnMethodName methodName = (FnMethodName)zSym(zChr(kS10, sizeof(kS10)));
                FnMethodRet methodRet = (FnMethodRet)zSym(zChr(kS11, sizeof(kS11)));
                FnMethodParamCount paramCount = (FnMethodParamCount)zSym(zChr(kS12, sizeof(kS12)));
                FnMethodParam paramAt = (FnMethodParam)zSym(zChr(kS13, sizeof(kS13)));
                FnMethodParamName paramName = (FnMethodParamName)zSym(zChr(kS14, sizeof(kS14)));
                FnFieldName fieldName = (FnFieldName)zSym(zChr(kS15, sizeof(kS15)));
                FnFieldOffset fieldOffset = (FnFieldOffset)zSym(zChr(kS16, sizeof(kS16)));
                FnFieldFlags fieldFlags = (FnFieldFlags)zSym(zChr(kS34, sizeof(kS34)));
                FnFieldType fieldType = (FnFieldType)zSym(zChr(kS17, sizeof(kS17)));
                FnTypeName typeName = (FnTypeName)zSym(zChr(kS18, sizeof(kS18)));
                FnFree il2cppFree = (FnFree)zSym(zChr(kS19, sizeof(kS19)));
                if (!assembliesFn || !assemblyImage || !getClass || !classMethods || !className) {
                    zAppendStr(&csW, @"// Thieu il2cpp API (khong dump duoc)\n");
                    [self lg:@"Thiếu il2cpp API"];
                    self.iDone = YES;
                } else {
                    size_t asmCount = 0;
                    const Il2CppAssembly **asms = assembliesFn(domain, &asmCount);
                    long totalClasses = 0, totalMethods = 0, totalFields = 0;
                    for (size_t ai = 0; ai < asmCount; ai++) {
                        if (self.dmpCancel) break;
                        const Il2CppImage *img = assemblyImage(asms[ai]);
                        if (!img) continue;
                        const char *asmName = imageName ? (imageName(img) ?: "?") : "?";
                        zAppendStr(&csW, @"// Image: %s\n", asmName);
                        [self lg:@"Dump il2cpp: %s", [NSString stringWithUTF8String:asmName]];
                        [self sP:0.65f + 0.35f * (float)ai / (float)(asmCount > 0 ? asmCount : 1)];
                        size_t cc = classCountFn ? classCountFn(img) : 0;
                        // Nhóm class theo namespace.
                        NSMutableDictionary<NSString *, NSMutableString *> *nsBuckets = [NSMutableDictionary dictionary];
                        NSMutableArray<NSString *> *nsOrder = [NSMutableArray array];
                        for (size_t ci = 0; ci < cc; ci++) {
                            const Il2CppClass *klass = getClass(img, ci);
                            if (!klass) continue;
                            const char *kName = className(klass) ?: "?";
                            const char *kNs = classNs ? (classNs(klass) ?: "") : "";
                            NSString *nsKey = [NSString stringWithUTF8String:kNs];
                            NSMutableString *bucket = nsBuckets[nsKey];
                            if (!bucket) { bucket = [NSMutableString string]; nsBuckets[nsKey] = bucket; [nsOrder addObject:nsKey]; }
                            [bucket appendFormat:@"\t// Class: %s.%s\n\tpublic class %s\n\t{\n", kNs, kName, kName];
                            // Fields
                            if (classFields) {
                                [bucket appendFormat:@"\t\t// Fields\n"];
                                void *iter = NULL;
                                const FieldInfo *f = NULL;
                                while ((f = classFields(klass, &iter)) != NULL) {
                                    const char *fName = fieldName ? (fieldName(f) ?: "?") : "?";
                                    NSString *ft = @"?";
                                    if (fieldType && typeName) {
                                        char *tn = typeName(fieldType(f));
                                        if (tn) { ft = [NSString stringWithUTF8String:tn]; if (il2cppFree) il2cppFree(tn); }
                                    }
                                    size_t fo = fieldOffset ? fieldOffset(f) : 0;
                                    // Field static (vd hang enum HitPart) khong co offset instance -> in // static, khong in // 0x0 gay hieu nham.
                                    if (fieldFlags && (fieldFlags(f) & 0x0010)) {
                                        [bucket appendFormat:@"\t\tpublic %@ %@; // static\n", ft, [NSString stringWithUTF8String:fName]];
                                    } else {
                                        [bucket appendFormat:@"\t\tpublic %@ %@; // 0x%lx\n", ft, [NSString stringWithUTF8String:fName], (unsigned long)fo];
                                    }
                                    totalFields++;
                                }
                                [bucket appendFormat:@"\n"];
                            }
                            // Methods
                            if (classMethods) {
                                [bucket appendFormat:@"\t\t// Methods\n"];
                                void *iter = NULL;
                                const MethodInfo *m = NULL;
                                while ((m = classMethods(klass, &iter)) != NULL) {
                                    void *mp = *(void **)m;
                                    const char *mName = methodName ? (methodName(m) ?: "?") : "?";
                                    NSMutableString *sig = [NSMutableString string];
                                    if (methodRet && typeName) {
                                        char *rt = typeName(methodRet(m));
                                        [sig appendFormat:@"%s", rt ?: "?"];
                                        if (rt && il2cppFree) il2cppFree(rt);
                                    } else [sig appendString:@"?"];
                                    [sig appendFormat:@" %s(", mName];
                                    if (paramCount && paramAt && typeName) {
                                        uint8_t pc = paramCount(m);
                                        for (uint8_t pi = 0; pi < pc; pi++) {
                                            char *pt = typeName(paramAt(m, pi));
                                            const char *pn = paramName ? (paramName(m, pi) ?: "") : "";
                                            [sig appendFormat:@"%s%s %s", pi ? ", " : "", pt ?: "?", pn];
                                            if (pt && il2cppFree) il2cppFree(pt);
                                        }
                                    }
                                    [sig appendString:@")"];
                                    int imgIdx = zIC((uintptr_t)mp, imgCount);
                                    if (imgIdx < 0) badIl2cpp++;
                                    uintptr_t b = 0, e = 0;
                                    if (imgIdx >= 0) zIR((uint32_t)imgIdx, &b, &e);
                                    unsigned long rva = imgIdx >= 0 ? (unsigned long)((uintptr_t)mp - b) : 0;
                                    [bucket appendFormat:@"\t\tpublic %@; // 0x%lx\n", sig, rva];
                                    totalMethods++;
                                }
                            }
                            [bucket appendFormat:@"\t}\n\n"];
                            totalClasses++;
                            if (totalClasses % 500 == 0) [self lg:@"  il2cpp: %ld classes…", totalClasses];
                        }
                        // Xuất namespace đã sắp xếp.
                        NSArray *sortedNs = [nsOrder sortedArrayUsingSelector:@selector(compare:)];
                        for (NSString *ns in sortedNs) {
                            zAppendStr(&csW, @"namespace %@\n{\n", ns);
                            zAppendObj(&csW, nsBuckets[ns]);
                            zAppendStr(&csW, @"}\n\n");
                        }
                    }
                    zAppendStr(&csW, @"// Tong: %ld classes, %ld methods, %ld fields\n", totalClasses, totalMethods, totalFields);
                    [self lg:@"il2cpp xong: %ld classes, %ld methods, %ld fields", totalClasses, totalMethods, totalFields];
                    self.iDone = YES;
                }
            }
        }
        if (self.dmpCancel) { [self lg:@"Đã hủy dump"]; zWriterClose(&csW, csPath, NULL); [[NSFileManager defaultManager] removeItemAtPath:csPath error:nil]; return; }
        if (!zWriterClose(&csW, csPath, &err)) [self lg:@"Ghi dump.cs lỗi: %@", err];
        else [self lg:@"Đã xuất dump.cs -> %@", csPath];
        // ---- Hau xu ly dump.cs: offsets.json/.h/.map + so sanh lan dump truoc ----
        if (self.dI && !self.csFailed) {
            NSFileManager *fm2 = [NSFileManager defaultManager];
            NSString *docs2 = [self dD];
            NSString *mapP = [docs2 stringByAppendingPathComponent:zStr(kS38, sizeof(kS38))];
            NSString *prevP = [docs2 stringByAppendingPathComponent:zStr(kS39, sizeof(kS39))];
            BOOL hadPrev = [fm2 fileExistsAtPath:mapP];
            if (hadPrev) {
                [fm2 removeItemAtPath:prevP error:nil];
                [fm2 moveItemAtPath:mapP toPath:prevP error:nil];
            }
            NSString *jsonP = self.dJ ? [docs2 stringByAppendingPathComponent:zStr(kS35, sizeof(kS35))] : nil;
            NSString *hP = self.dJ ? [docs2 stringByAppendingPathComponent:zStr(kS36, sizeof(kS36))] : nil;
            long nE = [self buildStructuredFromCs:csPath jsonPath:jsonP hPath:hP mapPath:mapP bundle:NSBundle.mainBundle.bundleIdentifier ?: @"?"];
            if (nE > 0) {
                if (self.dJ) [self lg:@"Đã xuất offsets.json + NexusOffsets.h (%ld mục offset)", nE];
                if (self.dDf && hadPrev) {
                    [self diffMapsNew:mapP prev:prevP out:[docs2 stringByAppendingPathComponent:zStr(kS37, sizeof(kS37))]];
                } else if (self.dDf) {
                    [self lg:@"So sánh: chưa có lần dump trước — từ lần dump sau sẽ có NexusDiff.txt"];
                }
            }
        }
        [self sP:1.0f];
        if (skippedObjC == 0 && badIl2cpp == 0) [self lg:@"Kiểm tra: tất cả offset nằm trong image — chính xác"];
        else [self lg:@"Kiểm tra: ObjC bỏ qua %ld method, il2cpp %ld method ngoài image", skippedObjC, badIl2cpp];
        NSMutableArray *doneFiles = [NSMutableArray array];
        [doneFiles addObject:zStr(kS21, sizeof(kS21))];
        if (self.dI) [doneFiles addObject:zStr(kS20, sizeof(kS20))];
        if (self.dI && self.dJ) {
            [doneFiles addObject:zStr(kS35, sizeof(kS35))];
            [doneFiles addObject:zStr(kS36, sizeof(kS36))];
        }
        if (self.dDf && [[NSFileManager defaultManager] fileExistsAtPath:[[self dD] stringByAppendingPathComponent:zStr(kS37, sizeof(kS37))]]) {
            [doneFiles addObject:zStr(kS37, sizeof(kS37))];
        }
        if (self.dER) { [doneFiles addObject:zStr(kS22, sizeof(kS22))]; [doneFiles addObject:zStr(kS23, sizeof(kS23))]; }
        [self lg:@"HOÀN TẤT. Documents: %@", [doneFiles componentsJoinedByString:@", "]];
    }
}

@end

__attribute__((constructor)) static void ZDCInit(void) {
    // Delay ngan 1–2s (lech timing, tranh fingerprint), roi hien panel + chay dump.
    double delay = 1.0 + (double)arc4random_uniform(1000) / 1000.0;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @try { [[ZDC sh] st]; } @catch (NSException *e) {}
    });
}
