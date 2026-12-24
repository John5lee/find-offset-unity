// NexusMetadataDump.m — phan dump metadata/il2cpp cua NexusOffsetDump.
// Duoc #include truc tiep tu NexusOffsetDump.m (cung 1 translation unit).
// KHONG co #import rieng — dung import + typedef cua file chinh.
// KHONG bien dich rieng — workflow chi build NexusOffsetDump.m.

// Streaming writer: file handle + 64KB buffer. Dump.cs / NexusOffsets.txt
// co the >100MB (game lon) - tich luy het trong NSMutableString se bi
// iOS jetsam-kill. Writer nay chi giu toi da ~64KB trong RAM, flush ra
// file khi day. Output BYTE-IDENTICAL voi tich luy cu (cung thu tu,
// cung format). Neu khong mo duoc file -> fallback tich luy trong bo nho
// (nhu cu) va log.
// ---------------------------------------------------------------------------
typedef struct {
    __strong NSFileHandle *handle; // nil = fallback in-memory
    __strong NSMutableString *buf; // flush buffer (file mode) / toan bo noi dung (fallback)
    BOOL useFile;
} ZWriter;

static void zWriterOpen(ZWriter *w, NSString *path) {
    w->handle = nil; w->buf = [NSMutableString string]; w->useFile = NO;
    @try {
        if ([[NSFileManager defaultManager] createFileAtPath:path contents:nil attributes:nil]) {
            NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:path];
            if (h) { w->handle = h; w->useFile = YES; }
        }
    } @catch (NSException *e) { w->handle = nil; w->useFile = NO; }
}

static void zWriterFlush(ZWriter *w) {
    if (!w || !w->useFile || !w->handle || w->buf.length == 0) return;
    @try {
        NSData *d = [w->buf dataUsingEncoding:NSUTF8StringEncoding];
        if (d) [w->handle writeData:d];
    } @catch (NSException *e) { /* best effort, khong crash app */ }
    [w->buf setString:@""];
}

static void zAppendObj(ZWriter *w, NSString *s) {
    if (!w || !s) return;
    if (!w->useFile) { [w->buf appendString:s]; return; }
    // File mode: chuoi lon (>64KB, vd bucket namespace) thi ghi theo chunk
    // 64KB, khong tao ban copy toan bo trong RAM.
    if (s.length > 65536) {
        zWriterFlush(w);
        NSUInteger len = s.length, off = 0;
        while (off < len) {
            NSUInteger n = MIN((NSUInteger)65536, len - off);
            NSString *chunk = [s substringWithRange:NSMakeRange(off, n)];
            @try { [w->handle writeData:[chunk dataUsingEncoding:NSUTF8StringEncoding]]; } @catch (NSException *e) { break; }
            off += n;
        }
        return;
    }
    [w->buf appendString:s];
    if (w->buf.length > 65536) zWriterFlush(w);
}

static void zAppendStr(ZWriter *w, NSString *fmt, ...) {
    if (!w || !fmt) return;
    va_list ap; va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    if (s) zAppendObj(w, s);
}

static BOOL zWriterClose(ZWriter *w, NSString *path, NSError **err) {
    if (!w) return NO;
    BOOL ok = YES;
    if (w->useFile) {
        zWriterFlush(w);
        @try { [w->handle closeFile]; } @catch (NSException *e) {
            ok = NO;
            if (err) *err = [NSError errorWithDomain:@"ZDC" code:1 userInfo:@{NSLocalizedDescriptionKey: e.reason ?: @"close failed"}];
        }
        w->handle = nil;
    } else {
        // Fallback: ghi toan bo noi dung da tich luy trong bo nho ra file.
        ok = [w->buf writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:err];
    }
    [w->buf setString:@""];
    return ok;
}

static const uint8_t *zMetaAt(ZMeta *m, uint32_t off, uint32_t size) {
    if (!m || !m->base || !m->end) return NULL;
    if (off > (uint32_t)(m->end - m->base)) return NULL;
    if (size > (uint32_t)(m->end - m->base) - off) return NULL;
    return m->base + off;
}
// String trong bang string metadata (idx = byte offset). Tra "?" neu loi.
static const char *zMetaStr(ZMeta *m, uint32_t idx) {
    if (!m || idx >= m->stringSize) return "?";
    const uint8_t *p = zMetaAt(m, m->stringOffset + idx, 1);
    if (!p) return "?";
    // Phai co NUL trong bang string.
    uint32_t maxLen = m->stringSize - idx;
    if (maxLen > 512) maxLen = 512;
    for (uint32_t i = 0; i < maxLen; i++) if (p[i] == 0) return (const char *)p;
    return "?";
}
// Pointer co nam trong 1 image da load khong.
static BOOL zValidateMetaHeader(ZMeta *m) {
    if (!m || !m->base || !m->end) return NO;
    if (m->version != 24 && m->version != 27 && m->version != 29 && m->version != 30 && m->version != 31 && m->version != 32) return NO;
    if (m->stringOffset == 0 || m->stringSize == 0 || m->stringSize > 200000000) return NO;
    if (!zMetaAt(m, m->stringOffset, m->stringSize)) return NO;
    if (m->typeDefinitionsOffset == 0 || m->typeDefinitionsSize == 0) return NO;
    if (!zMetaAt(m, m->typeDefinitionsOffset, m->typeDefinitionsSize)) return NO;
    if (m->imagesOffset == 0 || m->imagesSize == 0) return NO;
    if (!zMetaAt(m, m->imagesOffset, m->imagesSize)) return NO;
    if (m->imagesSize < m->imageDefSize) return NO;
    uint32_t imgCnt = m->imagesSize / m->imageDefSize;
    if (imgCnt == 0 || imgCnt > 10000) return NO;
    // ImageDef dau tien phai co nameIndex hop le.
    const ZImageDef *first = (const ZImageDef *)zMetaAt(m, m->imagesOffset, m->imageDefSize);
    if (!first) return NO;
    if (first->nameIndex >= m->stringSize) return NO;
    const char *nm = zMetaStr(m, first->nameIndex);
    if (!nm || nm[0] == 0 || strcmp(nm, "?") == 0) return NO;
    return YES;
}
static void zMetaElemSizes(ZMeta *m) {
    if (m->version == 24) {
        m->typeDefSize = m->hasRgctx ? (uint32_t)sizeof(ZTypeDef241) : (uint32_t)sizeof(ZTypeDef24);
        m->methodDefSize = m->hasRgctx ? (uint32_t)sizeof(ZMethodDef241) : (uint32_t)sizeof(ZMethodDef24);
        m->fieldDefSize = (uint32_t)sizeof(ZFieldDef24);
        m->paramDefSize = (uint32_t)sizeof(ZParamDef24);
    } else if (m->version == 31 || m->version == 32) {
        m->typeDefSize = (uint32_t)sizeof(ZTypeDef27);
        m->methodDefSize = (uint32_t)sizeof(ZMethodDef31);
        m->fieldDefSize = (uint32_t)sizeof(ZFieldDef27);
        m->paramDefSize = (uint32_t)sizeof(ZParamDef27);
    } else {
        m->typeDefSize = (uint32_t)sizeof(ZTypeDef27);
        m->methodDefSize = (uint32_t)sizeof(ZMethodDef27);
        m->fieldDefSize = (uint32_t)sizeof(ZFieldDef27);
        m->paramDefSize = (uint32_t)sizeof(ZParamDef27);
    }
    m->imageDefSize = m->hasRgctx ? 40 : (uint32_t)sizeof(ZImageDef);
    m->typeDefCount = m->typeDefSize ? m->typeDefinitionsSize / m->typeDefSize : 0;
    m->methodCount = m->methodDefSize ? m->methodsSize / m->methodDefSize : 0;
    m->fieldCount = m->fieldDefSize ? m->fieldsSize / m->fieldDefSize : 0;
    m->paramCount = m->paramDefSize ? m->parametersSize / m->paramDefSize : 0;
    m->imageCount = m->imageDefSize ? m->imagesSize / m->imageDefSize : 0;
    m->assemblyCount = m->assembliesSize / 64; // chi uoc luong, assembly size phu thuoc version
    m->genericContainerCount = m->genericContainersSize / (uint32_t)sizeof(ZGenericContainer);
    m->genericParamCount = m->genericParametersSize / (uint32_t)sizeof(ZGenericParameter);
}
// Parse header tai hdr (da thay magic). Thu ca 2 layout v24 (co/khong rgctx).
static BOOL zParseMetaHeader(const uint8_t *hdr, const uint8_t *end, uint32_t imgCount, ZMeta *m) {
    if (!hdr || !end || !m) return NO;
    memset(m, 0, sizeof(*m));
    m->base = hdr; m->end = end; m->imgCount = imgCount;
    uint32_t sanity = 0, ver = 0;
    if (!zRd32At(hdr, end, 0, &sanity) || sanity != 0xfab11baf) return NO;
    if (!zRd32At(hdr, end, 4, &ver)) return NO;
    if (ver != 24 && ver != 27 && ver != 29 && ver != 30 && ver != 31 && ver != 32) return NO;
    m->version = (int32_t)ver;
    // Cac field co dinh (offset 8..164) giong nhau moi version.
    uint32_t f[40];
    for (int i = 0; i < 40; i++) if (!zRd32At(hdr, end, 8 + (uint32_t)i * 4, &f[i])) return NO;
    m->stringOffset = f[4]; m->stringSize = f[5];
    m->methodsOffset = f[10]; m->methodsSize = f[11];
    m->parametersOffset = f[20]; m->parametersSize = f[21];
    m->fieldsOffset = f[22]; m->fieldsSize = f[23];
    m->genericParametersOffset = f[24]; m->genericParametersSize = f[25];
    m->genericParameterConstraintsOffset = f[26]; m->genericParameterConstraintsSize = f[27];
    m->genericContainersOffset = f[28]; m->genericContainersSize = f[29];
    m->nestedTypesOffset = f[30]; m->nestedTypesSize = f[31];
    m->interfacesOffset = f[32]; m->interfacesSize = f[33];
    m->typeDefinitionsOffset = f[38]; m->typeDefinitionsSize = f[39];
    // images/assemblies nam sau rgctxEntries (chi v24.1). Thu khong rgctx truoc.
    for (int attempt = 0; attempt < 2; attempt++) {
        m->hasRgctx = (attempt == 1);
        if (m->version != 24 && attempt == 1) break; // chi v24 moi co rgctx
        uint32_t imgOff = 168 + (m->hasRgctx ? 8 : 0);
        uint32_t v = 0;
        if (!zRd32At(hdr, end, imgOff, &m->imagesOffset)) continue;
        if (!zRd32At(hdr, end, imgOff + 4, &m->imagesSize)) continue;
        if (!zRd32At(hdr, end, imgOff + 8, &m->assembliesOffset)) continue;
        if (!zRd32At(hdr, end, imgOff + 12, &m->assembliesSize)) continue;
        (void)v;
        zMetaElemSizes(m);
        if (zValidateMetaHeader(m)) {
            // Tong kich thuoc = max(offset+size) cua moi section (ke ca cac
            // section sau assemblies) - dung de snapshot metadata.
            uint64_t tot = 0;
            for (int pi = 0; pi < 20; pi++) { uint64_t e = (uint64_t)f[pi * 2] + f[pi * 2 + 1]; if (e > tot) tot = e; }
            for (int pi = 20; pi < 31; pi++) {
                uint32_t o = 0, sz = 0;
                if (zRd32At(hdr, end, 8 + (uint32_t)pi * 8, &o) && zRd32At(hdr, end, 12 + (uint32_t)pi * 8, &sz)) {
                    uint64_t e = (uint64_t)o + sz; if (e > tot) tot = e;
                }
            }
            m->totalSize = tot > 0xFFFFFFFFull ? 0 : (uint32_t)tot;
            return YES;
        }
    }
    return NO;
}
// Thong ke chan doan cho scan metadata (de biet metadata that su vang hay scan loi).
static long g_metaScanRegions = 0, g_metaScanBytes = 0, g_metaMagicHits = 0, g_metaValidateFails = 0;
// Khai bao truoc: dinh nghia o duoi (sau zBuildReadRanges).
static BOOL zSafeRead(uintptr_t src, void *dst, size_t n);
static BOOL zSnapshotMeta(ZMeta *m, BOOL required);
static void zFreeMetaSnap(void);
static void zResetReadRanges(void);
// File metadata doc thang tu bundle (Path #0) - giu song buffer khi dump.
static __strong NSData *g_metaFileData = nil;
// Quet __DATA/__DATA_CONST cua moi image tim metadata header da giai ma.
// Pass 1: chi image trong app bundle (UnityFramework o do). Pass 2: tat ca image.
// Cuu truong hop metadata nam tran nhieu vung nho lien ke: zParseMetaHeader
// voi bound = cuoi 1 vung se validate rot du header that. Xu ly: doc header
// tho (264B) qua zSafeRead, tinh totalSize tu bang section, snapshot toan bo
// ve bo nho so huu (vm_read doc xuyen vung lien ke duoc), roi parse + validate
// day du tren ban copy. Sai thi huy snapshot — khong deref truc tiep nen an toan.
static BOOL zTryHeapCandidate(uintptr_t cand, uint32_t imgCount, ZMeta *m) {
    uint8_t hdr[264];
    if (!zSafeRead(cand, hdr, sizeof(hdr))) return NO;
    uint32_t magic = 0, ver = 0;
    memcpy(&magic, hdr, 4);
    memcpy(&ver, hdr + 4, 4);
    if (magic != 0xfab11baf) return NO;
    if (ver != 24 && ver != 27 && ver != 29 && ver != 30 && ver != 31 && ver != 32) return NO;
    // Tong kich thuoc = max(offset + size) cua ~31 cap section trong header.
    uint64_t tot = 0;
    for (int pi = 0; pi < 31; pi++) {
        uint32_t o = 0, sz = 0;
        if (zRd32At(hdr, hdr + sizeof(hdr), 8 + (uint32_t)pi * 8, &o) && zRd32At(hdr, hdr + sizeof(hdr), 12 + (uint32_t)pi * 8, &sz)) {
            uint64_t e = (uint64_t)o + sz;
            if (e > tot) tot = e;
        }
    }
    if (tot < 1048576 || tot > 384ull * 1024 * 1024) return NO;
    // Vai section bat buoc phai co (doc tu vi tri co dinh trong header).
    uint32_t strSz = 0, tdSz = 0, imgSz = 0;
    zRd32At(hdr, hdr + sizeof(hdr), 8 + 5 * 4, &strSz);
    zRd32At(hdr, hdr + sizeof(hdr), 8 + 39 * 4, &tdSz);
    zRd32At(hdr, hdr + sizeof(hdr), 168 + 4, &imgSz);
    if (strSz == 0 || tdSz == 0 || imgSz == 0) return NO;
    memset(m, 0, sizeof(*m));
    m->base = (const uint8_t *)cand;
    m->totalSize = (uint32_t)tot;
    m->imgCount = imgCount;
    if (!zSnapshotMeta(m, YES)) return NO;
    // m->base/end gio la ban snapshot — parse + validate day du tren ban copy.
    if (zParseMetaHeader(m->base, m->end, imgCount, m)) return YES;
    zFreeMetaSnap();
    return NO;
}

static BOOL zFindMetadata(uint32_t imgCount, ZMeta *m) {
    ZRange ranges[8];
    NSString *bundlePath = NSBundle.mainBundle.bundlePath;
    for (int pass = 0; pass < 2; pass++) {
        for (uint32_t i = 0; i < imgCount; i++) {
            const char *nm = _dyld_get_image_name(i);
            BOOL inBundle = nm && bundlePath && [[NSString stringWithUTF8String:nm] hasPrefix:bundlePath];
            if (pass == 0 && !inBundle) continue;
            if (pass == 1 && inBundle) continue;
            int n = zDataRanges(i, ranges, 8);
            for (int r = 0; r < n; r++) {
                const uint8_t *segStart = (const uint8_t *)ranges[r].start;
                const uint8_t *segEnd = (const uint8_t *)ranges[r].end;
                if (segEnd <= segStart) continue;
                for (const uint8_t *p = segStart; p + 4 <= segEnd; p += 4) {
                    uint32_t magic = 0;
                    memcpy(&magic, p, 4);
                    if (magic != 0xfab11baf) continue;
                    // Bound = cuoi image chua header.
                    uintptr_t ib = 0, ie = 0;
                    if (!zIR(i, &ib, &ie)) continue;
                    if (zParseMetaHeader(p, (const uint8_t *)ie, imgCount, m)) { zSnapshotMeta(m, NO); return YES; }
                }
            }
        }
    }
    // Pass 2: quet toan bo bo nho doc duoc (metadata co the nam tren heap,
    // khong phai __DATA). AN TOAN: doc bang vm_read_overwrite theo chunk
    // 256KB vao buffer rieng - vung bi unmap giua chung chi lam chunk do
    // fail, khong deref truc tiep nen khong crash. Tim thay magic thi
    // parse + snapshot ve bo nho so huu roi moi dung.
    {
        static uint8_t scanBuf[256 * 1024];
        vm_address_t addr = 0;
        vm_size_t size = 0;
        while (!gNexusCancelFlag) {
            mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
            vm_region_basic_info_data_64_t info;
            mach_port_t object_name = MACH_PORT_NULL;
            kern_return_t kr = vm_region_64(mach_task_self(), &addr, &size, VM_REGION_BASIC_INFO, (vm_region_info_t)&info, &count, &object_name);
            if (kr != KERN_SUCCESS) break;
            if ((info.protection & VM_PROT_READ) && size > 0) {
                if (size > 512ull * 1024 * 1024) {
                    // Bo qua vung qua lon (>512MB); metadata khong nam o do.
                } else if (g_metaScanBytes > 2L * 1024 * 1024 * 1024) {
                    break;
                } else {
                    g_metaScanRegions++;
                    g_metaScanBytes += (long)size;
                    uintptr_t rStart = (uintptr_t)addr;
                    uintptr_t rEnd = rStart + (uintptr_t)size;
                    uintptr_t off = 0;
                    while (off + 16 <= (uintptr_t)size && !gNexusCancelFlag) {
                        size_t want = (size_t)((uintptr_t)size - off);
                        if (want > sizeof(scanBuf)) want = sizeof(scanBuf);
                        vm_size_t got = 0;
                        kern_return_t rk = vm_read_overwrite(mach_task_self(), (vm_address_t)(rStart + off), (vm_size_t)want, (vm_address_t)scanBuf, &got);
                        if (rk != KERN_SUCCESS || got < 16) { off += 65536; continue; }
                        size_t scanLen = (size_t)got;
                        for (size_t j = 0; j + 16 <= scanLen; j += 16) {
                            uint32_t magic = 0;
                            memcpy(&magic, scanBuf + j, 4);
                            if (magic != 0xfab11baf) continue;
                            g_metaMagicHits++;
                            uintptr_t cand = rStart + off + (uintptr_t)j;
                            uint8_t probe[64];
                            if (!zSafeRead(cand, probe, sizeof(probe))) { g_metaValidateFails++; continue; }
                            if (zParseMetaHeader((const uint8_t *)cand, (const uint8_t *)rEnd, imgCount, m) && zSnapshotMeta(m, YES)) return YES;
                            // Cuu: metadata tran nhieu vung nho (bound 1 vung lam validate rot).
                            if (zTryHeapCandidate(cand, imgCount, m)) return YES;
                            g_metaValidateFails++;
                        }
                        if (scanLen <= 16) break;
                        off += (uintptr_t)(scanLen - 16);
                    }
                }
            }
            vm_address_t next = addr + size;
            if (next <= addr) break;
            addr = next;
        }
    }
    return NO;
}

// Il2CppType hop le khong (kiem tra enum type).
static BOOL zValidIl2CppType(uintptr_t tp, uint32_t imgCount) {
    if (!zPtrInImage(tp, imgCount)) return NO;
    int img = zIC(tp, imgCount);
    uintptr_t b = 0, e = 0;
    if (!zIR((uint32_t)img, &b, &e)) return NO;
    if (tp + 12 > e) return NO;
    uint32_t bits = 0;
    memcpy(&bits, (const void *)(tp + 8), 4);
    uint32_t ty = (bits >> 16) & 0xFF;
    switch (ty) {
        case 0x00: case 0x01: case 0x02: case 0x03: case 0x04: case 0x05: case 0x06: case 0x07:
        case 0x08: case 0x09: case 0x0a: case 0x0b: case 0x0c: case 0x0d: case 0x0e: case 0x0f:
        case 0x10: case 0x11: case 0x12: case 0x13: case 0x14: case 0x15: case 0x16: case 0x18:
        case 0x19: case 0x1b: case 0x1c: case 0x1d: case 0x1e: case 0x1f: case 0x20: case 0x21:
        case 0x40: case 0x41: case 0x45: case 0x55: return YES;
        default: return NO;
    }
}
// Tim Il2CppMetadataRegistration trong __DATA (fieldOffsetsCount == typeDefinitionsCount la check manh).
static BOOL zFindMetaReg(ZMeta *m) {
    ZRange ranges[8];
    NSString *bundlePath = NSBundle.mainBundle.bundlePath;
    for (int pass = 0; pass < 2; pass++) {
        for (uint32_t i = 0; i < m->imgCount; i++) {
            const char *nm = _dyld_get_image_name(i);
            BOOL inBundle = nm && bundlePath && [[NSString stringWithUTF8String:nm] hasPrefix:bundlePath];
            if (pass == 0 && !inBundle) continue;
            if (pass == 1 && inBundle) continue;
            int n = zDataRanges(i, ranges, 8);
            for (int r = 0; r < n; r++) {
                const uint8_t *segStart = (const uint8_t *)ranges[r].start;
                const uint8_t *segEnd = (const uint8_t *)ranges[r].end;
                if (segEnd <= segStart) continue;
                for (const uint8_t *p = segStart; p + 96 <= segEnd; p += 8) {
                    uintptr_t cand = (uintptr_t)p;
                    int32_t foCount = 0;
                    if (!zSafeRead(cand + 80, &foCount, 4)) continue;
                    if (foCount != (int32_t)m->typeDefCount || foCount <= 0) continue;
                    int32_t typesCnt = 0;
                    if (!zSafeRead(cand + 48, &typesCnt, 4)) continue;
                    if (typesCnt <= 0 || typesCnt < (int32_t)m->typeDefCount || typesCnt > 10000000) continue;
                    uintptr_t typesPtr = 0;
                    if (!zSafeRead(cand + 56, &typesPtr, 8)) continue;
                    if (!zPtrInImage(typesPtr, m->imgCount)) continue;
                    // Kiem tra 3 Il2CppType dau tien.
                    BOOL ok = YES;
                    for (int k = 0; k < 3 && k < typesCnt; k++) {
                        uintptr_t tptr = 0;
                        uintptr_t slot = typesPtr + (uintptr_t)k * 8;
                        if (!zPtrInImage(slot, m->imgCount)) { ok = NO; break; }
                        if (!zSafeRead(slot, &tptr, 8)) tptr = 0;
                        if (!zValidIl2CppType(tptr, m->imgCount)) { ok = NO; break; }
                    }
                    if (!ok) continue;
                    uintptr_t foPtr = 0;
                    if (!zSafeRead(cand + 88, &foPtr, 8)) continue;
                    if (foPtr != 0 && !zPtrInImage(foPtr, m->imgCount)) continue;
                    m->metaReg = p;
                    m->typesCount = (uint32_t)typesCnt;
                    m->typesPtr = typesPtr;
                    m->fieldOffsetsPtr = foPtr;
                    m->fieldOffsetsCount = (uint32_t)foCount;
                    return YES;
                }
            }
        }
    }
    return NO;
}
// CodeGenModule tim duoc (v24.2+).
static int zFindCodeGenModules(ZMeta *m, ZCodeGen *out, int maxOut) {
    int found = 0;
    ZRange ranges[8];
    NSString *bundlePath = NSBundle.mainBundle.bundlePath;
    for (int pass = 0; pass < 2 && found < maxOut; pass++) {
        for (uint32_t i = 0; i < m->imgCount && found < maxOut; i++) {
            const char *nm = _dyld_get_image_name(i);
            BOOL inBundle = nm && bundlePath && [[NSString stringWithUTF8String:nm] hasPrefix:bundlePath];
            if (pass == 0 && !inBundle) continue;
            if (pass == 1 && inBundle) continue;
            int n = zDataRanges(i, ranges, 8);
            for (int r = 0; r < n; r++) {
                const uint8_t *segStart = (const uint8_t *)ranges[r].start;
                const uint8_t *segEnd = (const uint8_t *)ranges[r].end;
                if (segEnd <= segStart) continue;
                for (const uint8_t *p = segStart; p + 24 <= segEnd && found < maxOut; p += 8) {
                    uintptr_t cand = (uintptr_t)p;
                    uintptr_t modNamePtr = 0;
                    memcpy(&modNamePtr, (const void *)cand, 8);
                    char nameBuf[256];
                    if (!zCStrAt(modNamePtr, m->imgCount, nameBuf, sizeof(nameBuf))) continue;
                    size_t nl = strlen(nameBuf);
                    if (nl < 5 || nl >= sizeof(nameBuf)) continue;
                    if (strcmp(nameBuf + nl - 4, ".dll") != 0) continue;
                    uint32_t mpCount = 0;
                    memcpy(&mpCount, (const void *)(cand + 8), 4);
                    if (mpCount == 0 || mpCount > m->methodCount) continue;
                    uintptr_t mpPtr = 0;
                    memcpy(&mpPtr, (const void *)(cand + 16), 8);
                    if (!zPtrInImage(mpPtr, m->imgCount)) continue;
                    // 3 entry dau phai la code pointer (nam trong 1 image).
                    BOOL ok = YES;
                    for (uint32_t k = 0; k < 3 && k < mpCount; k++) {
                        uintptr_t slot = mpPtr + (uintptr_t)k * 8;
                        if (!zPtrInImage(slot, m->imgCount)) { ok = NO; break; }
                        uintptr_t fn = 0;
                        memcpy(&fn, (const void *)slot, 8);
                        if (fn == 0 || !zPtrInImage(fn, m->imgCount)) { ok = NO; break; }
                    }
                    if (!ok) continue;
                    // De-dupe theo ten.
                    BOOL dup = NO;
                    for (int d = 0; d < found; d++) if (strcmp(out[d].name, nameBuf) == 0) { dup = YES; break; }
                    if (dup) continue;
                    strncpy(out[found].name, nameBuf, sizeof(out[found].name) - 1);
                    out[found].name[sizeof(out[found].name) - 1] = 0;
                    out[found].methodPointers = mpPtr;
                    out[found].methodPointerCount = mpCount;
                    found++;
                }
            }
        }
    }
    return found;
}
// Tim Il2CppCodeRegistration (v24.1, methodPointers toan cuc). Tra methodPointers + count.
static BOOL zFindCodeReg(ZMeta *m, uintptr_t *outPtr, uint32_t *outCount) {
    ZRange ranges[8];
    NSString *bundlePath = NSBundle.mainBundle.bundlePath;
    for (int pass = 0; pass < 2; pass++) {
        for (uint32_t i = 0; i < m->imgCount; i++) {
            const char *nm = _dyld_get_image_name(i);
            BOOL inBundle = nm && bundlePath && [[NSString stringWithUTF8String:nm] hasPrefix:bundlePath];
            if (pass == 0 && !inBundle) continue;
            if (pass == 1 && inBundle) continue;
            int n = zDataRanges(i, ranges, 8);
            for (int r = 0; r < n; r++) {
                const uint8_t *segStart = (const uint8_t *)ranges[r].start;
                const uint8_t *segEnd = (const uint8_t *)ranges[r].end;
                if (segEnd <= segStart) continue;
                for (const uint8_t *p = segStart; p + 16 <= segEnd; p += 8) {
                    uintptr_t cand = (uintptr_t)p;
                    uint32_t cnt = 0;
                    memcpy(&cnt, (const void *)cand, 4);
                    if (cnt != m->methodCount || cnt == 0) continue;
                    uintptr_t mpPtr = 0;
                    memcpy(&mpPtr, (const void *)(cand + 8), 8);
                    if (!zPtrInImage(mpPtr, m->imgCount)) continue;
                    BOOL ok = YES;
                    for (uint32_t k = 0; k < 3 && k < cnt; k++) {
                        uintptr_t slot = mpPtr + (uintptr_t)k * 8;
                        if (!zPtrInImage(slot, m->imgCount)) { ok = NO; break; }
                        uintptr_t fn = 0;
                        memcpy(&fn, (const void *)slot, 8);
                        if (fn == 0 || !zPtrInImage(fn, m->imgCount)) { ok = NO; break; }
                    }
                    if (!ok) continue;
                    *outPtr = mpPtr; *outCount = cnt;
                    return YES;
                }
            }
        }
    }
    return NO;
}
// ---------------------------------------------------------------------------
// Path #2 + #3: helpers (metadata header khong co / metadata bi ma hoa).
// ---------------------------------------------------------------------------
// Cache cac vung bo nho doc duoc (de check pointer heap an toan, khong goi
// vm_region cho moi pointer).
static ZRange g_readRanges[4096];
static int g_readRangeCount = -1;
static void zBuildReadRanges(void) {
    if (g_readRangeCount >= 0) return;
    g_readRangeCount = 0;
    vm_address_t addr = 0;
    vm_size_t size = 0;
    while (g_readRangeCount < 4096) {
        mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
        vm_region_basic_info_data_64_t info;
        mach_port_t object_name = MACH_PORT_NULL;
        kern_return_t kr = vm_region_64(mach_task_self(), &addr, &size, VM_REGION_BASIC_INFO, (vm_region_info_t)&info, &count, &object_name);
        if (kr != KERN_SUCCESS) break;
        if ((info.protection & VM_PROT_READ) && size > 0) {
            g_readRanges[g_readRangeCount].start = (uintptr_t)addr;
            g_readRanges[g_readRangeCount].end = (uintptr_t)addr + (uintptr_t)size;
            g_readRangeCount++;
        }
        vm_address_t next = addr + size;
        if (next <= addr) break;
        addr = next;
    }
    for (int i = 0; i < g_readRangeCount; i++)
        for (int j = i + 1; j < g_readRangeCount; j++)
            if (g_readRanges[j].start < g_readRanges[i].start) {
                ZRange t = g_readRanges[i]; g_readRanges[i] = g_readRanges[j]; g_readRanges[j] = t;
            }
}
// Reset cache vung doc duoc (goi dau moi lan dump - cache cu bo sot cac
// vung heap moi map sau lan dung dau tien).
static void zResetReadRanges(void) { g_readRangeCount = -1; }
// Doc bo nho bang vm_read_overwrite (kernel copy theo chunk 64KB): dia chi
// dich chua map / bi unmap giua chung -> tra NO, khong bao gio crash.
static BOOL zSafeRead(uintptr_t src, void *dst, size_t n) {
    if (src == 0 || !dst || n == 0) return NO;
    uint8_t *out = (uint8_t *)dst;
    size_t done = 0;
    while (done < n) {
        size_t chunk = n - done;
        if (chunk > 65536) chunk = 65536;
        vm_size_t got = 0;
        kern_return_t kr = vm_read_overwrite(mach_task_self(), (vm_address_t)(src + done), (vm_size_t)chunk, (vm_address_t)(out + done), &got);
        if (kr != KERN_SUCCESS || got == 0) return NO;
        done += (size_t)got;
    }
    return YES;
}
// Ban copy metadata so huu: dump doc tu ban copy nay nen vung goc bi
// unmap/thay doi giua chung cung khong crash.
static uint8_t *g_metaSnap = NULL;
static void zFreeMetaSnap(void) { free(g_metaSnap); g_metaSnap = NULL; }
static BOOL zSnapshotMeta(ZMeta *m, BOOL required) {
    if (!m || !m->base) return !required;
    if (m->totalSize == 0 || m->totalSize > 384u * 1024u * 1024u) return !required;
    uint8_t *buf = (uint8_t *)malloc(m->totalSize);
    if (!buf) return !required;
    if (!zSafeRead((uintptr_t)m->base, buf, m->totalSize)) { free(buf); return !required; }
    zFreeMetaSnap();
    g_metaSnap = buf;
    m->base = buf;
    m->end = buf + m->totalSize;
    return YES;
}
// Pointer co doc duoc n byte khong (heap + image). Goi truoc moi deref.
static BOOL zPtrReadableN(uintptr_t p, size_t n) {
    if (p == 0 || n == 0) return NO;
    zBuildReadRanges();
    int lo = 0, hi = g_readRangeCount - 1;
    while (lo <= hi) {
        int mid = (lo + hi) / 2;
        if (p < g_readRanges[mid].start) hi = mid - 1;
        else if (p >= g_readRanges[mid].end) lo = mid + 1;
        else return (p + n <= g_readRanges[mid].end);
    }
    return NO;
}
static BOOL zRdPtr(uintptr_t p, uintptr_t *out) {
    if (!out) return NO;
    if (zPtrReadableN(p, 8)) { memcpy(out, (const void *)p, 8); return YES; }
    return zSafeRead(p, out, 8);
}
static BOOL zRd32(uintptr_t p, uint32_t *out) {
    if (!out) return NO;
    if (zPtrReadableN(p, 4)) { memcpy(out, (const void *)p, 4); return YES; }
    return zSafeRead(p, out, 4);
}
static BOOL zRd16(uintptr_t p, uint16_t *out) {
    if (!out) return NO;
    if (zPtrReadableN(p, 2)) { memcpy(out, (const void *)p, 2); return YES; }
    return zSafeRead(p, out, 2);
}
static BOOL zRd8(uintptr_t p, uint8_t *out) {
    if (!out) return NO;
    if (zPtrReadableN(p, 1)) { memcpy(out, (const void *)p, 1); return YES; }
    return zSafeRead(p, out, 1);
}
// C string ASCII tai pointer doc duoc (khong chi trong image). NULL neu khong hop le.
static const char *zCStrReadable(uintptr_t p, char *buf, size_t bufSize) {
    if (p == 0 || !buf || bufSize == 0) return NULL;
    size_t i = 0;
    for (; i + 1 < bufSize; i++) {
        uint8_t ch = 0;
        if (!zRd8(p + i, &ch)) return NULL;
        char c = (char)ch;
        if (c == 0) { buf[i] = 0; return buf; }
        if (ch < 0x20 || ch > 0x7E) return NULL;
        buf[i] = c;
    }
    return NULL;
}
// Tim Il2CppMetadataRegistration KHONG can header (Path #2). Validate doc lap.
static BOOL zFindMetaRegNoHeader(uint32_t imgCount, uintptr_t *outReg, uintptr_t *outTypesPtr, uint32_t *outTypesCnt, uintptr_t *outFoPtr, uint32_t *outFoCnt) {
    ZRange ranges[8];
    NSString *bundlePath = NSBundle.mainBundle.bundlePath;
    for (int pass = 0; pass < 2; pass++) {
        for (uint32_t i = 0; i < imgCount; i++) {
            const char *nm = _dyld_get_image_name(i);
            BOOL inBundle = nm && bundlePath && [[NSString stringWithUTF8String:nm] hasPrefix:bundlePath];
            if (pass == 0 && !inBundle) continue;
            if (pass == 1 && inBundle) continue;
            int n = zDataRanges(i, ranges, 8);
            for (int r = 0; r < n; r++) {
                const uint8_t *segStart = (const uint8_t *)ranges[r].start;
                const uint8_t *segEnd = (const uint8_t *)ranges[r].end;
                if (segEnd <= segStart) continue;
                for (const uint8_t *p = segStart; p + 96 <= segEnd; p += 8) {
                    uintptr_t cand = (uintptr_t)p;
                    int32_t foCount = 0;
                    if (!zSafeRead(cand + 80, &foCount, 4)) continue;
                    if (foCount < 1 || foCount > 100000) continue;
                    int32_t typesCnt = 0;
                    if (!zSafeRead(cand + 48, &typesCnt, 4)) continue;
                    if (typesCnt < 1 || typesCnt > 10000000) continue;
                    uintptr_t typesPtr = 0;
                    if (!zSafeRead(cand + 56, &typesPtr, 8)) continue;
                    if (!zPtrInImage(typesPtr, imgCount)) continue;
                    BOOL ok = YES;
                    for (int k = 0; k < 3 && k < typesCnt; k++) {
                        uintptr_t tptr = 0;
                        uintptr_t slot = typesPtr + (uintptr_t)k * 8;
                        if (!zPtrInImage(slot, imgCount)) { ok = NO; break; }
                        if (!zSafeRead(slot, &tptr, 8)) tptr = 0;
                        if (!zValidIl2CppType(tptr, imgCount)) { ok = NO; break; }
                    }
                    if (!ok) continue;
                    uintptr_t foPtr = 0;
                    if (!zSafeRead(cand + 88, &foPtr, 8)) continue;
                    if (foPtr != 0) {
                        if (!zPtrInImage(foPtr, imgCount)) continue;
                        for (int k = 0; k < 3 && k < foCount; k++) {
                            uintptr_t entry = 0;
                            uintptr_t slot = foPtr + (uintptr_t)k * 8;
                            if (!zPtrInImage(slot, imgCount)) { ok = NO; break; }
                            if (!zSafeRead(slot, &entry, 8)) { ok = NO; break; }
                            if (entry != 0 && !zPtrInImage(entry, imgCount)) { ok = NO; break; }
                        }
                        if (!ok) continue;
                    }
                    if (outReg) *outReg = cand;
                    if (outTypesPtr) *outTypesPtr = typesPtr;
                    if (outTypesCnt) *outTypesCnt = (uint32_t)typesCnt;
                    if (outFoPtr) *outFoPtr = foPtr;
                    if (outFoCnt) *outFoCnt = (uint32_t)foCount;
                    return YES;
                }
            }
        }
    }
    return NO;
}
// Quet NGUOC tu seed (16-byte steps, toi da 128MB) tim header magic.
// Chi quet trong vung doc duoc chua seed (tranh doc vung chua map).
static BOOL zBackwardFindHeader(uintptr_t seed, uint32_t imgCount, ZMeta *m) {
    if (seed == 0 || !m) return NO;
    vm_address_t addr = (vm_address_t)seed;
    vm_size_t size = 0;
    mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
    vm_region_basic_info_data_64_t info;
    mach_port_t object_name = MACH_PORT_NULL;
    kern_return_t kr = vm_region_64(mach_task_self(), &addr, &size, VM_REGION_BASIC_INFO, (vm_region_info_t)&info, &count, &object_name);
    if (kr != KERN_SUCCESS) return NO;
    if (!(info.protection & VM_PROT_READ)) return NO;
    uintptr_t regionStart = (uintptr_t)addr;
    uintptr_t regionEnd = regionStart + (uintptr_t)size;
    uintptr_t lo = seed > (uintptr_t)(128 * 1024 * 1024) ? seed - (uintptr_t)(128 * 1024 * 1024) : regionStart;
    if (lo < regionStart) lo = regionStart;
    uintptr_t p = seed & ~(uintptr_t)15;
    long steps = 0;
    while (1) {
        uint32_t magic = 0;
        if (!zRd32(p, &magic)) break;
        if ((++steps & 0x3FFF) == 0 && gNexusCancelFlag) return NO;
        if (magic == 0xfab11baf) {
            if (zParseMetaHeader((const uint8_t *)p, (const uint8_t *)regionEnd, imgCount, m)) return YES;
        }
        if (p <= lo || p < 16) break;
        p -= 16;
    }
    return NO;
}
// ---- Path #3: runtime structures (domain walk) ----
// Layout ung vien cho Il2CppDomain: (assembliesOff, assemblyCountOff).
typedef struct { uint32_t asmOff, cntOff; } ZDomLayout;
static const ZDomLayout zDomLayouts[] = { {8, 16}, {16, 24}, {0, 8} };
// Layout ung vien cho Il2CppClass fields/methods.
typedef struct { uint32_t fOff, fcOff, mOff, mcOff; } ZClsLayout;
static const ZClsLayout zClsLayouts[] = { {216, 224, 264, 272}, {232, 240, 280, 288}, {200, 208, 248, 256} };
// Layout ung vien cho Il2CppImage.types (Il2CppClass**).
static const uint32_t zImageTypesOffs[] = { 64, 72, 80 };
// Kiem tra 1 ung vien domain. Tra YES + layout neu tat ca check pass.
static BOOL zValidateDomain(uintptr_t domPtr, uint32_t imgCount, uint32_t *outAsmOff, uint32_t *outCntOff, uintptr_t *outAsmArr, uint32_t *outAsmCnt) {
    (void)imgCount;
    if (!zPtrReadableN(domPtr, 32)) return NO;
    for (size_t li = 0; li < sizeof(zDomLayouts) / sizeof(zDomLayouts[0]); li++) {
        uint32_t asmOff = zDomLayouts[li].asmOff;
        uint32_t cntOff = zDomLayouts[li].cntOff;
        int32_t cnt = 0;
        if (!zRd32(domPtr + cntOff, (uint32_t *)&cnt)) continue;
        if (cnt < 1 || cnt > 1000) continue;
        uintptr_t asmArr = 0;
        if (!zRdPtr(domPtr + asmOff, &asmArr)) continue;
        if (!zPtrReadableN(asmArr, (size_t)cnt * 8)) continue;
        uintptr_t asm0 = 0;
        if (!zRdPtr(asmArr, &asm0)) continue;
        if (!zPtrReadableN(asm0, 8)) continue;
        uintptr_t imgPtr = 0;
        if (!zRdPtr(asm0, &imgPtr)) continue; // Il2CppAssembly.image tai offset 0
        if (!zPtrReadableN(imgPtr, 40)) continue;
        uintptr_t namePtr = 0;
        if (!zRdPtr(imgPtr, &namePtr)) continue; // Il2CppImage.name tai offset 0
        char nameBuf[256];
        if (!zCStrReadable(namePtr, nameBuf, sizeof(nameBuf))) continue;
        size_t nl = strlen(nameBuf);
        if (nl < 5 || strcmp(nameBuf + nl - 4, ".dll") != 0) continue;
        uint32_t typeCount = 0;
        if (!zRd32(imgPtr + 28, &typeCount)) continue; // Il2CppImage.typeCount tai offset 28
        if (typeCount < 1 || typeCount > 100000) continue;
        if (outAsmOff) *outAsmOff = asmOff;
        if (outCntOff) *outCntOff = cntOff;
        if (outAsmArr) *outAsmArr = asmArr;
        if (outAsmCnt) *outAsmCnt = (uint32_t)cnt;
        return YES;
    }
    return NO;
}
// Kiem tra 1 Il2CppClass + tim layout fields/methods. Tra YES + layout neu pass.
static BOOL zValidateClass(uintptr_t clsPtr, uint32_t imgCount, uint32_t *outFOff, uint32_t *outFcOff, uint32_t *outMOff, uint32_t *outMcOff) {
    (void)imgCount;
    if (!zPtrReadableN(clsPtr, 32)) return NO;
    uintptr_t namePtr = 0, nsPtr = 0;
    if (!zRdPtr(clsPtr + 16, &namePtr)) return NO; // Il2CppClass.name
    if (!zRdPtr(clsPtr + 24, &nsPtr)) return NO;   // Il2CppClass.namespaze
    char nameBuf[512];
    if (!zCStrReadable(namePtr, nameBuf, sizeof(nameBuf))) return NO;
    if (nameBuf[0] == 0) return NO;
    char nsBuf[512];
    if (nsPtr != 0 && !zCStrReadable(nsPtr, nsBuf, sizeof(nsBuf))) return NO;
    for (size_t li = 0; li < sizeof(zClsLayouts) / sizeof(zClsLayouts[0]); li++) {
        uint32_t fOff = zClsLayouts[li].fOff, fcOff = zClsLayouts[li].fcOff;
        uint32_t mOff = zClsLayouts[li].mOff, mcOff = zClsLayouts[li].mcOff;
        uint16_t fc = 0, mc = 0;
        if (!zRd16(clsPtr + fcOff, &fc)) continue;
        if (!zRd16(clsPtr + mcOff, &mc)) continue;
        if (fc > 10000 || mc > 10000) continue;
        uintptr_t fieldsPtr = 0, methodsPtr = 0;
        if (!zRdPtr(clsPtr + fOff, &fieldsPtr)) continue;
        if (!zRdPtr(clsPtr + mOff, &methodsPtr)) continue;
        if (fc > 0 && !zPtrReadableN(fieldsPtr, (size_t)fc * 32)) continue;
        if (mc > 0 && !zPtrReadableN(methodsPtr, (size_t)mc * 8)) continue;
        if (mc > 0) {
            uintptr_t m0 = 0;
            if (!zRdPtr(methodsPtr, &m0)) continue;
            if (!zPtrReadableN(m0, 80)) continue;
            uintptr_t mName = 0;
            if (!zRdPtr(m0 + 16, &mName)) continue; // MethodInfo.name tai 16
            char mBuf[512];
            if (!zCStrReadable(mName, mBuf, sizeof(mBuf))) continue;
            if (mBuf[0] == 0) continue;
        }
        if (fc > 0) {
            uintptr_t fName = 0;
            if (!zRdPtr(fieldsPtr, &fName)) continue; // FieldInfo.name tai 0
            char fBuf[512];
            if (!zCStrReadable(fName, fBuf, sizeof(fBuf))) continue;
            if (fBuf[0] == 0) continue;
        }
        if (outFOff) *outFOff = fOff;
        if (outFcOff) *outFcOff = fcOff;
        if (outMOff) *outMOff = mOff;
        if (outMcOff) *outMcOff = mcOff;
        return YES;
    }
    return NO;
}
// Tim Il2CppClass** types cua image (thu cac offset ung vien). Tra pointer hoac 0.
static uintptr_t zFindImageTypes(uintptr_t imgPtr, uint32_t typeCount, uint32_t imgCount) {
    (void)imgCount;
    for (size_t i = 0; i < sizeof(zImageTypesOffs) / sizeof(zImageTypesOffs[0]); i++) {
        uintptr_t typesPtr = 0;
        if (!zRdPtr(imgPtr + zImageTypesOffs[i], &typesPtr)) continue;
        if (typesPtr == 0) continue;
        if (!zPtrReadableN(typesPtr, 8)) continue;
        uintptr_t cls0 = 0;
        if (!zRdPtr(typesPtr, &cls0)) continue;
        if (!zPtrReadableN(cls0, 32)) continue;
        uintptr_t namePtr = 0;
        if (!zRdPtr(cls0 + 16, &namePtr)) continue;
        char buf[512];
        if (!zCStrReadable(namePtr, buf, sizeof(buf))) continue;
        if (buf[0] == 0) continue;
        if (typeCount == 0) continue;
        return typesPtr;
    }
    return 0;
}
// Giai Il2CppType RUNTIME (pointer, khong phai metadata index) -> ten.
// Khac zTypeNameByPtr (dung metadata klassIndex): o day data la pointer.
static void zRuntimeTypeName(uintptr_t tptr, char *out, size_t outSize, int depth) {
    if (!out || outSize == 0) return;
    out[0] = 0;
    if (depth > 8) { snprintf(out, outSize, "?"); return; }
    if (!zPtrReadableN(tptr, 12)) { snprintf(out, outSize, "?"); return; }
    uintptr_t data = 0;
    uint32_t bits = 0;
    memcpy(&data, (const void *)tptr, 8);
    memcpy(&bits, (const void *)(tptr + 8), 4);
    uint32_t ty = (bits >> 16) & 0xFF;
    BOOL byrefBit = ((bits >> 30) & 1) != 0;
    char inner[1024];
    switch (ty) {
        case 0x01: snprintf(out, outSize, "System.Void"); break;
        case 0x02: snprintf(out, outSize, "System.Boolean"); break;
        case 0x03: snprintf(out, outSize, "System.Char"); break;
        case 0x04: snprintf(out, outSize, "System.SByte"); break;
        case 0x05: snprintf(out, outSize, "System.Byte"); break;
        case 0x06: snprintf(out, outSize, "System.Int16"); break;
        case 0x07: snprintf(out, outSize, "System.UInt16"); break;
        case 0x08: snprintf(out, outSize, "System.Int32"); break;
        case 0x09: snprintf(out, outSize, "System.UInt32"); break;
        case 0x0a: snprintf(out, outSize, "System.Int64"); break;
        case 0x0b: snprintf(out, outSize, "System.UInt64"); break;
        case 0x0c: snprintf(out, outSize, "System.Single"); break;
        case 0x0d: snprintf(out, outSize, "System.Double"); break;
        case 0x0e: snprintf(out, outSize, "System.String"); break;
        case 0x18: snprintf(out, outSize, "System.IntPtr"); break;
        case 0x19: snprintf(out, outSize, "System.UIntPtr"); break;
        case 0x1c: snprintf(out, outSize, "System.Object"); break;
        case 0x16: snprintf(out, outSize, "System.TypedReference"); break;
        case 0x1b: snprintf(out, outSize, "System.IntPtr"); break;
        case 0x11: case 0x12: case 0x55: { // CLASS / VALUETYPE / ENUM: data = Il2CppClass*
            if (!zPtrReadableN(data, 32)) { snprintf(out, outSize, "?"); break; }
            uintptr_t cn = 0, ns = 0;
            if (!zRdPtr(data + 16, &cn) || !zRdPtr(data + 24, &ns)) { snprintf(out, outSize, "?"); break; }
            char cnBuf[512], nsBuf[512];
            if (!zCStrReadable(cn, cnBuf, sizeof(cnBuf))) { snprintf(out, outSize, "?"); break; }
            if (ns != 0 && !zCStrReadable(ns, nsBuf, sizeof(nsBuf))) nsBuf[0] = 0;
            else if (ns == 0) nsBuf[0] = 0;
            if (nsBuf[0]) snprintf(out, outSize, "%s.%s", nsBuf, cnBuf);
            else snprintf(out, outSize, "%s", cnBuf);
            break;
        }
        case 0x0f: { // PTR
            zRuntimeTypeName(data, inner, sizeof(inner), depth + 1);
            snprintf(out, outSize, "%s*", inner);
            break;
        }
        case 0x1d: { // SZARRAY
            zRuntimeTypeName(data, inner, sizeof(inner), depth + 1);
            snprintf(out, outSize, "%s[]", inner);
            break;
        }
        case 0x14: { // ARRAY: etype ptr (0), rank u8 (8)
            if (!zPtrReadableN(data, 9)) { snprintf(out, outSize, "?"); break; }
            uintptr_t etype = 0; uint8_t rank = 0;
            memcpy(&etype, (const void *)data, 8);
            memcpy(&rank, (const void *)(data + 8), 1);
            if (rank == 0 || rank > 32) rank = 1;
            zRuntimeTypeName(etype, inner, sizeof(inner), depth + 1);
            char commas[40] = {0};
            for (int k = 1; k < rank && k < 35; k++) strncat(commas, ",", sizeof(commas) - strlen(commas) - 1);
            snprintf(out, outSize, "%s[%s]", inner, commas);
            break;
        }
        case 0x15: { // GENERICINST: cached_class tai +24, context.class_inst tai +8
            if (!zPtrReadableN(data, 32)) { snprintf(out, outSize, "?"); break; }
            uintptr_t cached = 0, classInst = 0;
            if (!zRdPtr(data + 24, &cached)) { snprintf(out, outSize, "?"); break; }
            if (!zPtrReadableN(cached, 32)) { snprintf(out, outSize, "?"); break; }
            uintptr_t cn = 0, ns = 0;
            if (!zRdPtr(cached + 16, &cn) || !zRdPtr(cached + 24, &ns)) { snprintf(out, outSize, "?"); break; }
            char cnBuf[512], nsBuf[512];
            if (!zCStrReadable(cn, cnBuf, sizeof(cnBuf))) { snprintf(out, outSize, "?"); break; }
            if (ns != 0 && !zCStrReadable(ns, nsBuf, sizeof(nsBuf))) nsBuf[0] = 0;
            else if (ns == 0) nsBuf[0] = 0;
            char full[1024];
            if (nsBuf[0]) snprintf(full, sizeof(full), "%s.%s", nsBuf, cnBuf);
            else snprintf(full, sizeof(full), "%s", cnBuf);
            if (!zRdPtr(data + 8, &classInst)) { snprintf(out, outSize, "%s", full); break; }
            if (classInst == 0 || !zPtrReadableN(classInst, 16)) { snprintf(out, outSize, "%s", full); break; }
            uint32_t argc = 0;
            memcpy(&argc, (const void *)classInst, 4);
            if (argc > 16) argc = 16;
            uintptr_t argv = 0;
            if (!zRdPtr(classInst + 8, &argv)) { snprintf(out, outSize, "%s", full); break; }
            if (!zPtrReadableN(argv, (size_t)argc * 8)) { snprintf(out, outSize, "%s", full); break; }
            char args[1024] = {0};
            for (uint32_t k = 0; k < argc; k++) {
                uintptr_t argPtr = 0;
                memcpy(&argPtr, (const void *)(argv + (uintptr_t)k * 8), 8);
                char one[512];
                zRuntimeTypeName(argPtr, one, sizeof(one), depth + 1);
                if (k) strncat(args, ", ", sizeof(args) - strlen(args) - 1);
                strncat(args, one, sizeof(args) - strlen(args) - 1);
            }
            snprintf(out, outSize, "%s<%s>", full, args);
            break;
        }
        case 0x10: { // BYREF
            zRuntimeTypeName(data, inner, sizeof(inner), depth + 1);
            snprintf(out, outSize, "%s&", inner);
            break;
        }
        case 0x13: case 0x1e: { // VAR / MVAR: khong co metadata -> fallback "T"
            snprintf(out, outSize, "T");
            break;
        }
        default: snprintf(out, outSize, "?"); break;
    }
    if (byrefBit && ty != 0x10 && out[0] != 0 && strcmp(out, "?") != 0) {
        size_t L = strlen(out);
        if (L + 1 < outSize) { out[L] = '&'; out[L + 1] = 0; }
    }
}
// Doc TypeDefinition tai index (version-aware). Tra con tro hoac NULL.
static const uint8_t *zTypeDefAt(ZMeta *m, int32_t idx) {
    if (idx < 0 || idx >= (int32_t)m->typeDefCount) return NULL;
    return zMetaAt(m, m->typeDefinitionsOffset + (uint32_t)idx * m->typeDefSize, m->typeDefSize);
}
// Lay cac field cua TypeDefinition (version-aware) vao bien out.
typedef struct { uint32_t nameIndex, namespaceIndex, byvalTypeIndex, declaringTypeIndex, parentIndex, elementTypeIndex, genericContainerIndex, flags, fieldStart, methodStart; uint16_t method_count, field_count; uint32_t bitfield, token; } ZTypeDefInfo;
static BOOL zTypeDefInfo(ZMeta *m, int32_t idx, ZTypeDefInfo *out) {
    const uint8_t *p = zTypeDefAt(m, idx);
    if (!p || !out) return NO;
    memset(out, 0, sizeof(*out));
    if (m->version == 24) {
        if (m->hasRgctx) {
            const ZTypeDef241 *t = (const ZTypeDef241 *)p;
            out->nameIndex = t->nameIndex; out->namespaceIndex = t->namespaceIndex;
            out->byvalTypeIndex = t->byvalTypeIndex; out->declaringTypeIndex = t->declaringTypeIndex;
            out->parentIndex = t->parentIndex; out->elementTypeIndex = t->elementTypeIndex;
            out->genericContainerIndex = t->genericContainerIndex; out->flags = t->flags;
            out->fieldStart = t->fieldStart; out->methodStart = t->methodStart;
            out->method_count = t->method_count; out->field_count = t->field_count;
            out->bitfield = t->bitfield; out->token = t->token;
        } else {
            const ZTypeDef24 *t = (const ZTypeDef24 *)p;
            out->nameIndex = t->nameIndex; out->namespaceIndex = t->namespaceIndex;
            out->byvalTypeIndex = t->byvalTypeIndex; out->declaringTypeIndex = t->declaringTypeIndex;
            out->parentIndex = t->parentIndex; out->elementTypeIndex = t->elementTypeIndex;
            out->genericContainerIndex = t->genericContainerIndex; out->flags = t->flags;
            out->fieldStart = t->fieldStart; out->methodStart = t->methodStart;
            out->method_count = t->method_count; out->field_count = t->field_count;
            out->bitfield = t->bitfield; out->token = t->token;
        }
    } else {
        const ZTypeDef27 *t = (const ZTypeDef27 *)p;
        out->nameIndex = t->nameIndex; out->namespaceIndex = t->namespaceIndex;
        out->byvalTypeIndex = t->byvalTypeIndex; out->declaringTypeIndex = t->declaringTypeIndex;
        out->parentIndex = t->parentIndex; out->elementTypeIndex = t->elementTypeIndex;
        out->genericContainerIndex = t->genericContainerIndex; out->flags = t->flags;
        out->fieldStart = t->fieldStart; out->methodStart = t->methodStart;
        out->method_count = t->method_count; out->field_count = t->field_count;
        out->bitfield = t->bitfield; out->token = t->token;
    }
    return YES;
}
// Ten day du cua TypeDefinition (namespace.name). Tra vao buf.
static void zFullTypeDefName(ZMeta *m, int32_t idx, char *buf, size_t bufSize) {
    if (!buf || bufSize == 0) return;
    buf[0] = 0;
    ZTypeDefInfo info;
    if (!zTypeDefInfo(m, idx, &info)) { snprintf(buf, bufSize, "?"); return; }
    const char *nm = zMetaStr(m, info.nameIndex);
    const char *ns = zMetaStr(m, info.namespaceIndex);
    if (!ns || ns[0] == 0 || strcmp(ns, "?") == 0) snprintf(buf, bufSize, "%s", nm);
    else snprintf(buf, bufSize, "%s.%s", ns, nm);
}
// Ten generic parameter (tu GenericContainer). Tra "T" neu khong giai duoc.
static void zGenericParamName(ZMeta *m, int32_t genericContainerIndex, int32_t paramIndex, char *buf, size_t bufSize) {
    if (!buf || bufSize == 0) return;
    snprintf(buf, bufSize, "T");
    if (genericContainerIndex < 0 || genericContainerIndex >= (int32_t)m->genericContainerCount) return;
    const ZGenericContainer *gc = (const ZGenericContainer *)zMetaAt(m, m->genericContainersOffset + (uint32_t)genericContainerIndex * (uint32_t)sizeof(ZGenericContainer), (uint32_t)sizeof(ZGenericContainer));
    if (!gc) return;
    if (paramIndex < 0 || paramIndex >= gc->type_argc) return;
    int32_t gpIdx = gc->genericParameterStart + paramIndex;
    if (gpIdx < 0 || gpIdx >= (int32_t)m->genericParamCount) return;
    const ZGenericParameter *gp = (const ZGenericParameter *)zMetaAt(m, m->genericParametersOffset + (uint32_t)gpIdx * (uint32_t)sizeof(ZGenericParameter), (uint32_t)sizeof(ZGenericParameter));
    if (!gp) return;
    const char *nm = zMetaStr(m, gp->nameIndex);
    if (nm && nm[0] != 0 && strcmp(nm, "?") != 0) snprintf(buf, bufSize, "%s", nm);
}
// Giai Il2CppType tai pointer thanh ten (de quy, gioi han depth). typeGC = generic container cua type chua no (cho VAR), methodGC = cua method (cho MVAR).
static void zTypeNameByPtr(ZMeta *m, uintptr_t tptr, char *out, size_t outSize, int depth, int32_t typeGC, int32_t methodGC) {
    if (!out || outSize == 0) return;
    out[0] = 0;
    if (depth > 8) { snprintf(out, outSize, "?"); return; }
    if (!zPtrInImage(tptr, m->imgCount)) { snprintf(out, outSize, "?"); return; }
    int img = zIC(tptr, m->imgCount);
    uintptr_t b = 0, e = 0;
    if (!zIR((uint32_t)img, &b, &e) || tptr + 12 > e) { snprintf(out, outSize, "?"); return; }
    ZIl2CppType t;
    memcpy(&t, (const void *)tptr, sizeof(t));
    uint32_t ty = (t.bits >> 16) & 0xFF;
    uint32_t attrs = t.bits & 0xFFFF;
    (void)attrs;
    BOOL byrefBit = ((t.bits >> 30) & 1) != 0;
    char inner[1024];
    switch (ty) {
        case 0x01: snprintf(out, outSize, "System.Void"); break;
        case 0x02: snprintf(out, outSize, "System.Boolean"); break;
        case 0x03: snprintf(out, outSize, "System.Char"); break;
        case 0x04: snprintf(out, outSize, "System.SByte"); break;
        case 0x05: snprintf(out, outSize, "System.Byte"); break;
        case 0x06: snprintf(out, outSize, "System.Int16"); break;
        case 0x07: snprintf(out, outSize, "System.UInt16"); break;
        case 0x08: snprintf(out, outSize, "System.Int32"); break;
        case 0x09: snprintf(out, outSize, "System.UInt32"); break;
        case 0x0a: snprintf(out, outSize, "System.Int64"); break;
        case 0x0b: snprintf(out, outSize, "System.UInt64"); break;
        case 0x0c: snprintf(out, outSize, "System.Single"); break;
        case 0x0d: snprintf(out, outSize, "System.Double"); break;
        case 0x0e: snprintf(out, outSize, "System.String"); break;
        case 0x18: snprintf(out, outSize, "System.IntPtr"); break;
        case 0x19: snprintf(out, outSize, "System.UIntPtr"); break;
        case 0x1c: snprintf(out, outSize, "System.Object"); break;
        case 0x16: snprintf(out, outSize, "System.TypedReference"); break;
        case 0x1b: snprintf(out, outSize, "System.IntPtr"); break;
        case 0x11: case 0x12: case 0x55: {
            char full[512];
            zFullTypeDefName(m, t.data.klassIndex, full, sizeof(full));
            snprintf(out, outSize, "%s", full);
            break;
        }
        case 0x0f: { // PTR
            zTypeNameByPtr(m, (uintptr_t)t.data.type, inner, sizeof(inner), depth + 1, typeGC, methodGC);
            snprintf(out, outSize, "%s*", inner);
            break;
        }
        case 0x1d: { // SZARRAY
            zTypeNameByPtr(m, (uintptr_t)t.data.type, inner, sizeof(inner), depth + 1, typeGC, methodGC);
            snprintf(out, outSize, "%s[]", inner);
            break;
        }
        case 0x14: { // ARRAY (Il2CppArrayType: etype ptr, rank u8, ...)
            uintptr_t arrPtr = (uintptr_t)t.data.array;
            if (!zPtrInImage(arrPtr, m->imgCount)) { snprintf(out, outSize, "?"); break; }
            uintptr_t etype = 0; uint8_t rank = 0;
            memcpy(&etype, (const void *)arrPtr, 8);
            memcpy(&rank, (const void *)(arrPtr + 8), 1);
            if (rank == 0 || rank > 32) rank = 1;
            zTypeNameByPtr(m, etype, inner, sizeof(inner), depth + 1, typeGC, methodGC);
            char commas[40] = {0};
            for (int k = 1; k < rank && k < 35; k++) strncat(commas, ",", sizeof(commas) - strlen(commas) - 1);
            snprintf(out, outSize, "%s[%s]", inner, commas);
            break;
        }
        case 0x15: { // GENERICINST (Il2CppGenericClass: typeDefIndex i32, context {class_inst ptr, method_inst ptr}, cached_class ptr)
            uintptr_t gcPtr = (uintptr_t)t.data.generic_class;
            if (!zPtrInImage(gcPtr, m->imgCount)) { snprintf(out, outSize, "?"); break; }
            int32_t tdIdx = 0;
            memcpy(&tdIdx, (const void *)gcPtr, 4);
            char full[512];
            zFullTypeDefName(m, tdIdx, full, sizeof(full));
            uintptr_t classInst = 0;
            memcpy(&classInst, (const void *)(gcPtr + 8), 8);
            if (classInst == 0 || !zPtrInImage(classInst, m->imgCount)) { snprintf(out, outSize, "%s", full); break; }
            uint32_t argc = 0;
            memcpy(&argc, (const void *)classInst, 4);
            if (argc > 16) argc = 16;
            uintptr_t argv = 0;
            memcpy(&argv, (const void *)(classInst + 8), 8);
            if (!zPtrInImage(argv, m->imgCount)) { snprintf(out, outSize, "%s", full); break; }
            char args[1024] = {0};
            for (uint32_t k = 0; k < argc; k++) {
                uintptr_t argPtr = 0;
                memcpy(&argPtr, (const void *)(argv + (uintptr_t)k * 8), 8);
                char one[512];
                zTypeNameByPtr(m, argPtr, one, sizeof(one), depth + 1, typeGC, methodGC);
                if (k) strncat(args, ", ", sizeof(args) - strlen(args) - 1);
                strncat(args, one, sizeof(args) - strlen(args) - 1);
            }
            snprintf(out, outSize, "%s<%s>", full, args);
            break;
        }
        case 0x10: { // BYREF
            zTypeNameByPtr(m, (uintptr_t)t.data.type, inner, sizeof(inner), depth + 1, typeGC, methodGC);
            snprintf(out, outSize, "%s&", inner);
            break;
        }
        case 0x13: { // VAR
            char gp[128];
            zGenericParamName(m, typeGC, t.data.genericParameterIndex, gp, sizeof(gp));
            snprintf(out, outSize, "%s", gp);
            break;
        }
        case 0x1e: { // MVAR
            char gp[128];
            zGenericParamName(m, methodGC, t.data.genericParameterIndex, gp, sizeof(gp));
            snprintf(out, outSize, "%s", gp);
            break;
        }
        default: snprintf(out, outSize, "?"); break;
    }
    // Byref bit (khi type khong phai BYREF).
    if (byrefBit && ty != 0x10 && out[0] != 0 && strcmp(out, "?") != 0) {
        size_t L = strlen(out);
        if (L + 1 < outSize) { out[L] = '&'; out[L + 1] = 0; }
    }
}
// Giai Il2CppType theo TypeIndex (index vao types[]).
static void zTypeNameByIndex(ZMeta *m, int32_t typeIndex, char *out, size_t outSize, int32_t typeGC, int32_t methodGC) {
    if (!out || outSize == 0) return;
    out[0] = 0;
    if (typeIndex < 0 || typeIndex >= (int32_t)m->typesCount || m->typesPtr == 0) { snprintf(out, outSize, "?"); return; }
    uintptr_t slot = m->typesPtr + (uintptr_t)typeIndex * 8;
    if (!zPtrInImage(slot, m->imgCount)) { snprintf(out, outSize, "?"); return; }
    uintptr_t tptr = 0;
    if (!zSafeRead(slot, &tptr, 8)) tptr = 0;
    zTypeNameByPtr(m, tptr, out, outSize, 0, typeGC, methodGC);
}
// Offset cua instance field, hoac -1 neu khong xac dinh duoc (khong bao gio doan).
static int32_t zFieldOffset(ZMeta *m, int32_t typeDefIndex, int32_t fieldIndexInType, int isValueType) {
    if (!m->metaReg || m->fieldOffsetsPtr == 0) return -1;
    if (typeDefIndex < 0 || typeDefIndex >= (int32_t)m->typeDefCount) return -1;
    uintptr_t entryPtr = m->fieldOffsetsPtr + (uintptr_t)typeDefIndex * 8;
    if (!zPtrInImage(entryPtr, m->imgCount)) return -1;
    uintptr_t fieldArr = 0;
    memcpy(&fieldArr, (const void *)entryPtr, 8);
    if (fieldArr == 0 || !zPtrInImage(fieldArr, m->imgCount)) return -1;
    uintptr_t offPtr = fieldArr + (uintptr_t)fieldIndexInType * 4;
    if (!zPtrInImage(offPtr, m->imgCount)) return -1;
    int32_t off = 0;
    memcpy(&off, (const void *)offPtr, 4);
    if (off < 0) return -1;
    if (isValueType) {
        off -= 16; // 64-bit: tru object header (nhu Il2CppDumper)
        if (off < 0) return -1;
    }
    return off;
}

// ---------------------------------------------------------------------------
// Panel + lg
// ---------------------------------------------------------------------------
- (BOOL)dumpCsFromMetadata:(ZWriter *)w imgCount:(uint32_t)imgCount badIl2cpp:(long *)badIl2cpp {
    // Lam moi trang thai quet cho lan chay nay.
    zResetReadRanges();
    zFreeMetaSnap();
    g_metaFileData = nil;
    gNexusCancelFlag = self.dmpCancel;
    ZMeta meta;
    // Path #0: doc thang file global-metadata.dat trong bundle (khong quet
    // bo nho - an toan nhat). Chi thua khi file bi ma hoa / strip ten.
    {
        NSString *bp = NSBundle.mainBundle.bundlePath;
        NSMutableArray<NSString *> *cands = [NSMutableArray arrayWithObjects:
            [bp stringByAppendingPathComponent:zStr(kS24, sizeof(kS24))],
            [bp stringByAppendingPathComponent:zStr(kS25, sizeof(kS25))], nil];
        NSString *fwDir = [bp stringByAppendingPathComponent:@"Frameworks"];
        for (NSString *f in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:fwDir error:nil] ?: @[]) {
            if ([f containsString:@"Unity"]) {
                [cands addObject:[[fwDir stringByAppendingPathComponent:f] stringByAppendingPathComponent:zStr(kS24, sizeof(kS24))]];
            }
        }
        for (NSString *c in cands) {
            if (gNexusCancelFlag) break;
            NSData *d = [NSData dataWithContentsOfFile:c options:NSDataReadingMappedIfSafe error:nil];
            if (!d || d.length < 256) continue;
            memset(&meta, 0, sizeof(meta));
            if (zParseMetaHeader((const uint8_t *)d.bytes, (const uint8_t *)d.bytes + d.length, imgCount, &meta)) {
                g_metaFileData = d; // giu buffer song trong luc dump
                [self lg:@"il2cpp: dung metadata (file global-metadata.dat) - version %d", meta.version];
                return [self dumpCsWithMeta:w meta:meta imgCount:imgCount badIl2cpp:badIl2cpp];
            }
        }
    }
    // Path #1: header scan __DATA + Pass 2 quet heap an toan (vm_read).
    memset(&meta, 0, sizeof(meta));
    if (zFindMetadata(imgCount, &meta)) {
        [self lg:@"il2cpp: dung metadata (header) - version %d", meta.version];
        return [self dumpCsWithMeta:w meta:meta imgCount:imgCount badIl2cpp:badIl2cpp];
    }
    if (gNexusCancelFlag) return NO;
    // Game giai ma metadata muon (man hinh cho / login): doi roi quet lai 2 lan.
    for (int retry = 0; retry < 2 && !gNexusCancelFlag; retry++) {
        int waitSec = retry == 0 ? 6 : 12;
        [self lg:@"il2cpp metadata: chua thay — doi %ds roi quet lai (lan %d/2)…", waitSec, retry + 1];
        for (int s = 0; s < waitSec * 2 && !gNexusCancelFlag; s++) {
            [NSThread sleepForTimeInterval:0.5];
            gNexusCancelFlag = self.dmpCancel;
        }
        if (gNexusCancelFlag) break;
        memset(&meta, 0, sizeof(meta));
        if (zFindMetadata(imgCount, &meta)) {
            [self lg:@"il2cpp: dung metadata (header, quet lai) - version %d", meta.version];
            return [self dumpCsWithMeta:w meta:meta imgCount:imgCount badIl2cpp:badIl2cpp];
        }
    }
    if (gNexusCancelFlag) return NO;
    // Path #2: MetaReg-first + backward header search.
    uintptr_t reg = 0, typesPtr = 0, foPtr = 0;
    uint32_t typesCnt = 0, foCnt = 0;
    if (zFindMetaRegNoHeader(imgCount, &reg, &typesPtr, &typesCnt, &foPtr, &foCnt)) {
        (void)reg; (void)typesCnt; (void)foCnt;
        uintptr_t seed = 0;
        if (foPtr != 0) {
            uintptr_t e0 = 0;
            if (zRdPtr(foPtr, &e0) && e0 != 0) seed = e0;
        }
        if (seed == 0 && typesPtr != 0) {
            uintptr_t t0 = 0;
            if (zRdPtr(typesPtr, &t0) && t0 != 0) seed = t0;
        }
        if (seed != 0) {
            memset(&meta, 0, sizeof(meta));
            if (zBackwardFindHeader(seed, imgCount, &meta)) {
                zSnapshotMeta(&meta, NO);
                [self lg:@"il2cpp: dung metadata (qua MetaReg) - version %d", meta.version];
                return [self dumpCsWithMeta:w meta:meta imgCount:imgCount badIl2cpp:badIl2cpp];
            }
        }
        [self lg:@"il2cpp metadata (Path #2): tim thay MetaReg nhung khong tim thay header nguoc"];
    }
    if (gNexusCancelFlag) return NO;
    // Path #3: runtime structures walk (metadata bi ma hoa / khong co trong
    // bo nho). Moi lan doc deu qua zRd*/zSafeRead + validate domain/class
    // nhieu lop: false-positive chi lam that bai, khong crash.
    if ([self dumpCsFromRuntime:w imgCount:imgCount badIl2cpp:badIl2cpp]) {
        return YES;
    }
    [self lg:@"il2cpp metadata: KHONG TIM THAY - quet %ld vung (%ld MB), %ld magic, %ld validate fail",
             g_metaScanRegions, g_metaScanBytes / 1048576, g_metaMagicHits, g_metaValidateFails];
    return NO;
}

// Dump dump.cs tu ZMeta da parse (dung chung cho Path #1 + #2).
- (BOOL)dumpCsWithMeta:(ZWriter *)w meta:(ZMeta)meta imgCount:(uint32_t)imgCount badIl2cpp:(long *)badIl2cpp {
    BOOL haveMetaReg = zFindMetaReg(&meta);
    if (!haveMetaReg) [self lg:@"il2cpp metadata: khong tim thay MetadataRegistration - type se la ?"];
    ZCodeGen modules[512];
    int moduleCount = zFindCodeGenModules(&meta, modules, 512);
    [self lg:@"il2cpp metadata: %d CodeGenModule, MetaReg %@", moduleCount, haveMetaReg ? @"co" : @"khong"];
    uintptr_t globalMethodPtrs = 0;
    uint32_t globalMethodCount = 0;
    BOOL haveCodeReg = NO;
    if (moduleCount == 0) {
        haveCodeReg = zFindCodeReg(&meta, &globalMethodPtrs, &globalMethodCount);
        if (haveCodeReg) [self lg:@"il2cpp metadata: dung CodeRegistration toan cuc (v24.1)"];
    }
    long totalClasses = 0, totalMethods = 0, totalFields = 0, unknownRVA = 0;
    for (uint32_t imgIdx = 0; imgIdx < meta.imageCount; imgIdx++) {
        if (self.dmpCancel) break;
        const ZImageDef *imgDef = (const ZImageDef *)zMetaAt(&meta, meta.imagesOffset + imgIdx * meta.imageDefSize, meta.imageDefSize);
        if (!imgDef) continue;
        const char *asmName = zMetaStr(&meta, imgDef->nameIndex);
        zAppendStr(w, @"// Image: %s\n", asmName);
        [self lg:@"Dump il2cpp (metadata): %s", [NSString stringWithUTF8String:asmName]];
        [self sP:0.65f + 0.35f * (float)imgIdx / (float)(meta.imageCount > 0 ? meta.imageCount : 1)];
        // CodeGenModule cua image nay (khop theo ten).
        ZCodeGen *cg = NULL;
        for (int k = 0; k < moduleCount; k++) {
            if (strcmp(modules[k].name, asmName) == 0) { cg = &modules[k]; break; }
        }
        // Nhom class theo namespace.
        NSMutableDictionary<NSString *, NSMutableString *> *nsBuckets = [NSMutableDictionary dictionary];
        NSMutableArray<NSString *> *nsOrder = [NSMutableArray array];
        int32_t typeStart = imgDef->typeStart;
        uint32_t typeCount = imgDef->typeCount;
        for (uint32_t ti = 0; ti < typeCount; ti++) {
            if (self.dmpCancel) break;
            int32_t typeDefIndex = typeStart + (int32_t)ti;
            ZTypeDefInfo tinfo;
            if (!zTypeDefInfo(&meta, typeDefIndex, &tinfo)) continue;
            const char *kName = zMetaStr(&meta, tinfo.nameIndex);
            const char *kNs = zMetaStr(&meta, tinfo.namespaceIndex);
            if (!kName || strcmp(kName, "?") == 0) continue;
            if (!kNs || strcmp(kNs, "?") == 0) kNs = "";
            NSString *nsKey = [NSString stringWithUTF8String:kNs];
            NSMutableString *bucket = nsBuckets[nsKey];
            if (!bucket) { bucket = [NSMutableString string]; nsBuckets[nsKey] = bucket; [nsOrder addObject:nsKey]; }
            [bucket appendFormat:@"\t// Class: %s.%s\n\tpublic class %s\n\t{\n", kNs, kName, kName];
            int isValueType = (tinfo.bitfield & 0x1) != 0;
            // Fields
            [bucket appendFormat:@"\t\t// Fields\n"];
            int32_t instFieldIdx = 0;
            int32_t fStart = (int32_t)tinfo.fieldStart;
            for (uint32_t fi = 0; fi < tinfo.field_count && fStart >= 0; fi++) {
                int32_t fieldDefIndex = (int32_t)tinfo.fieldStart + (int32_t)fi;
                if (fieldDefIndex < 0 || fieldDefIndex >= (int32_t)meta.fieldCount) continue;
                const uint8_t *fp = zMetaAt(&meta, meta.fieldsOffset + (uint32_t)fieldDefIndex * meta.fieldDefSize, meta.fieldDefSize);
                if (!fp) continue;
                uint32_t fNameIdx = 0; int32_t fTypeIdx = -1;
                if (meta.version == 24) {
                    const ZFieldDef24 *fd = (const ZFieldDef24 *)fp;
                    fNameIdx = fd->nameIndex; fTypeIdx = fd->typeIndex;
                } else {
                    const ZFieldDef27 *fd = (const ZFieldDef27 *)fp;
                    fNameIdx = fd->nameIndex; fTypeIdx = fd->typeIndex;
                }
                const char *fName = zMetaStr(&meta, fNameIdx);
                char ft[1024];
                zTypeNameByIndex(&meta, fTypeIdx, ft, sizeof(ft), (int32_t)tinfo.genericContainerIndex, -1);
                // Field flags tu Il2CppType.attrs (FIELD_ATTRIBUTE_STATIC=0x0010, LITERAL=0x0040).
                BOOL isStatic = NO;
                if (fTypeIdx >= 0 && fTypeIdx < (int32_t)meta.typesCount && meta.typesPtr != 0) {
                    uintptr_t slot = meta.typesPtr + (uintptr_t)fTypeIdx * 8;
                    if (zPtrInImage(slot, imgCount)) {
                        uintptr_t tptr = 0;
                        if (!zSafeRead(slot, &tptr, 8)) tptr = 0;
                        if (zPtrInImage(tptr, imgCount)) {
                            uint32_t bits = 0;
                            memcpy(&bits, (const void *)(tptr + 8), 4);
                            uint32_t attrs = bits & 0xFFFF;
                            if ((attrs & 0x0010) || (attrs & 0x0040)) isStatic = YES;
                        }
                    }
                }
                if (isStatic) {
                    [bucket appendFormat:@"\t\tpublic %s %s; // static\n", ft, [NSString stringWithUTF8String:fName]];
                } else {
                    int32_t off = zFieldOffset(&meta, typeDefIndex, instFieldIdx, isValueType);
                    if (off >= 0) [bucket appendFormat:@"\t\tpublic %s %s; // 0x%x\n", ft, [NSString stringWithUTF8String:fName], (unsigned)off];
                    else [bucket appendFormat:@"\t\tpublic %s %s; // ?\n", ft, [NSString stringWithUTF8String:fName]];
                    instFieldIdx++;
                }
                totalFields++;
            }
            [bucket appendFormat:@"\n"];
            // Methods
            [bucket appendFormat:@"\t\t// Methods\n"];
            int32_t mStart = (int32_t)tinfo.methodStart;
            for (uint32_t mi = 0; mi < tinfo.method_count && mStart >= 0; mi++) {
                int32_t methodDefIndex = (int32_t)tinfo.methodStart + (int32_t)mi;
                if (methodDefIndex < 0 || methodDefIndex >= (int32_t)meta.methodCount) continue;
                const uint8_t *mp = zMetaAt(&meta, meta.methodsOffset + (uint32_t)methodDefIndex * meta.methodDefSize, meta.methodDefSize);
                if (!mp) continue;
                uint32_t mNameIdx = 0; int32_t mRetIdx = -1, mParamStart = 0, mGenericContainer = -1, mMethodIndex = -1;
                uint32_t mToken = 0; uint16_t mParamCount = 0;
                if (meta.version == 24) {
                    if (meta.hasRgctx) {
                        const ZMethodDef241 *md = (const ZMethodDef241 *)mp;
                        mNameIdx = md->nameIndex; mRetIdx = md->returnType; mParamStart = md->parameterStart;
                        mGenericContainer = md->genericContainerIndex; mMethodIndex = md->methodIndex;
                        mToken = md->token; mParamCount = md->parameterCount;
                    } else {
                        const ZMethodDef24 *md = (const ZMethodDef24 *)mp;
                        mNameIdx = md->nameIndex; mRetIdx = md->returnType; mParamStart = md->parameterStart;
                        mGenericContainer = md->genericContainerIndex;
                        mToken = md->token; mParamCount = md->parameterCount;
                    }
                } else if (meta.version == 31 || meta.version == 32) {
                    const ZMethodDef31 *md = (const ZMethodDef31 *)mp;
                    mNameIdx = md->nameIndex; mRetIdx = md->returnType; mParamStart = md->parameterStart;
                    mGenericContainer = md->genericContainerIndex;
                    mToken = md->token; mParamCount = md->parameterCount;
                } else {
                    const ZMethodDef27 *md = (const ZMethodDef27 *)mp;
                    mNameIdx = md->nameIndex; mRetIdx = md->returnType; mParamStart = md->parameterStart;
                    mGenericContainer = md->genericContainerIndex;
                    mToken = md->token; mParamCount = md->parameterCount;
                }
                const char *mName = zMetaStr(&meta, mNameIdx);
                char rt[1024];
                zTypeNameByIndex(&meta, mRetIdx, rt, sizeof(rt), (int32_t)tinfo.genericContainerIndex, mGenericContainer);
                NSMutableString *sig = [NSMutableString string];
                [sig appendFormat:@"%s %s(", rt, [NSString stringWithUTF8String:mName]];
                for (uint16_t pi = 0; pi < mParamCount && mParamStart >= 0; pi++) {
                    int32_t paramDefIndex = mParamStart + pi;
                    if (paramDefIndex < 0 || paramDefIndex >= (int32_t)meta.paramCount) continue;
                    const uint8_t *pp = zMetaAt(&meta, meta.parametersOffset + (uint32_t)paramDefIndex * meta.paramDefSize, meta.paramDefSize);
                    if (!pp) continue;
                    uint32_t pNameIdx = 0; int32_t pTypeIdx = -1;
                    if (meta.version == 24) {
                        const ZParamDef24 *pd = (const ZParamDef24 *)pp;
                        pNameIdx = pd->nameIndex; pTypeIdx = pd->typeIndex;
                    } else {
                        const ZParamDef27 *pd = (const ZParamDef27 *)pp;
                        pNameIdx = pd->nameIndex; pTypeIdx = pd->typeIndex;
                    }
                    const char *pName = zMetaStr(&meta, pNameIdx);
                    char pt[1024];
                    zTypeNameByIndex(&meta, pTypeIdx, pt, sizeof(pt), (int32_t)tinfo.genericContainerIndex, mGenericContainer);
                    [sig appendFormat:@"%s%s %s", pi ? ", " : "", pt, [NSString stringWithUTF8String:pName]];
                }
                [sig appendString:@")"];
                // Method RVA: CodeGenModule (token) hoac CodeRegistration (methodIndex). Khong co -> 0x0 + comment.
                uintptr_t methodPtr = 0;
                if (cg) {
                    uint32_t tokIdx = (mToken & 0x00FFFFFF);
                    if (tokIdx >= 1 && tokIdx <= cg->methodPointerCount) {
                        uintptr_t slot = cg->methodPointers + (uintptr_t)(tokIdx - 1) * 8;
                        if (zPtrInImage(slot, imgCount)) memcpy(&methodPtr, (const void *)slot, 8);
                    }
                } else if (haveCodeReg && mMethodIndex >= 0 && (uint32_t)mMethodIndex < globalMethodCount) {
                    uintptr_t slot = globalMethodPtrs + (uintptr_t)mMethodIndex * 8;
                    if (zPtrInImage(slot, imgCount)) memcpy(&methodPtr, (const void *)slot, 8);
                }
                if (methodPtr != 0) {
                    int imgIdx2 = zIC(methodPtr, imgCount);
                    if (imgIdx2 >= 0) {
                        uintptr_t b = 0, e = 0;
                        zIR((uint32_t)imgIdx2, &b, &e);
                        [bucket appendFormat:@"\t\tpublic %@; // 0x%lx\n", sig, (unsigned long)(methodPtr - b)];
                    } else {
                        [bucket appendFormat:@"\t\tpublic %@; // 0x0 (no method pointer)\n", sig];
                        unknownRVA++;
                        if (badIl2cpp) (*badIl2cpp)++;
                    }
                } else {
                    [bucket appendFormat:@"\t\tpublic %@; // 0x0 (no method pointer)\n", sig];
                    unknownRVA++;
                }
                totalMethods++;
            }
            [bucket appendFormat:@"\t}\n\n"];
            totalClasses++;
            if (totalClasses % 500 == 0) [self lg:@"  il2cpp (metadata): %ld classes…", totalClasses];
        }
        NSArray *sortedNs = [nsOrder sortedArrayUsingSelector:@selector(compare:)];
        for (NSString *ns in sortedNs) {
            zAppendStr(w, @"namespace %@\n{\n", ns);
            zAppendObj(w, nsBuckets[ns]);
            zAppendStr(w, @"}\n\n");
        }
    }
    zAppendStr(w, @"// Tong: %ld classes, %ld methods, %ld fields\n", totalClasses, totalMethods, totalFields);
    [self lg:@"il2cpp (metadata) xong: %ld classes, %ld methods, %ld fields, %ld method RVA chua xac dinh", totalClasses, totalMethods, totalFields, unknownRVA];
    return YES;
}

// Path #3: dump dump.cs tu runtime structures (domain walk), khong can metadata.
// Chi dung khi metadata bi ma hoa / khong co trong bo nho.
- (BOOL)dumpCsFromRuntime:(ZWriter *)w imgCount:(uint32_t)imgCount badIl2cpp:(long *)badIl2cpp {
    @try {
        // Tim Il2CppDomain: quet __DATA/__DATA_CONST tim pointer toi domain hop le.
        // Domain nam tren heap -> pre-filter: pointer heap (>= 0x100000000, khong trong image).
        uintptr_t domPtr = 0;
        uint32_t domAsmOff = 0, domCntOff = 0;
        uintptr_t domAsmArr = 0;
        uint32_t domAsmCnt = 0;
        ZRange ranges[8];
        NSString *bundlePath = NSBundle.mainBundle.bundlePath;
        BOOL foundDom = NO;
        for (int pass = 0; pass < 2 && !foundDom; pass++) {
            for (uint32_t i = 0; i < imgCount && !foundDom; i++) {
                const char *nm = _dyld_get_image_name(i);
                BOOL inBundle = nm && bundlePath && [[NSString stringWithUTF8String:nm] hasPrefix:bundlePath];
                if (pass == 0 && !inBundle) continue;
                if (pass == 1 && inBundle) continue;
                int n = zDataRanges(i, ranges, 8);
                for (int r = 0; r < n && !foundDom; r++) {
                    const uint8_t *segStart = (const uint8_t *)ranges[r].start;
                    const uint8_t *segEnd = (const uint8_t *)ranges[r].end;
                    if (segEnd <= segStart) continue;
                    for (const uint8_t *p = segStart; p + 8 <= segEnd && !foundDom; p += 8) {
                        uintptr_t cand = 0;
                        if (!zSafeRead((uintptr_t)p, &cand, 8)) continue;
                        if (cand < (uintptr_t)0x100000000) continue;
                        if (zPtrInImage(cand, imgCount)) continue; // domain nam tren heap, khong trong image
                        if (zValidateDomain(cand, imgCount, &domAsmOff, &domCntOff, &domAsmArr, &domAsmCnt)) {
                            domPtr = cand;
                            foundDom = YES;
                        }
                    }
                }
            }
        }
        (void)domAsmOff; (void)domCntOff;
        if (!foundDom || domPtr == 0) {
            [self lg:@"il2cpp runtime (Path #3): khong tim thay Il2CppDomain"];
            return NO;
        }
        [self lg:@"il2cpp: dung runtime structures (domain) - %u assemblies", domAsmCnt];
        long totalClasses = 0, totalMethods = 0, totalFields = 0, unknownRVA = 0;
        for (uint32_t ai = 0; ai < domAsmCnt; ai++) {
            if (self.dmpCancel) break;
            uintptr_t asmPtr = 0;
            if (!zRdPtr(domAsmArr + (uintptr_t)ai * 8, &asmPtr)) continue;
            if (!zPtrReadableN(asmPtr, 8)) continue;
            uintptr_t imgPtr = 0;
            if (!zRdPtr(asmPtr, &imgPtr)) continue; // Il2CppAssembly.image tai 0
            if (!zPtrReadableN(imgPtr, 40)) continue;
            uintptr_t asmNamePtr = 0;
            if (!zRdPtr(imgPtr, &asmNamePtr)) continue;
            char asmNameBuf[256];
            if (!zCStrReadable(asmNamePtr, asmNameBuf, sizeof(asmNameBuf))) continue;
            uint32_t typeCount = 0;
            if (!zRd32(imgPtr + 28, &typeCount)) continue;
            if (typeCount == 0 || typeCount > 100000) continue;
            uintptr_t typesPtr = zFindImageTypes(imgPtr, typeCount, imgCount);
            if (typesPtr == 0) {
                [self lg:@"il2cpp runtime: %s - khong tim thay types array, bo qua", asmNameBuf];
                continue;
            }
            zAppendStr(w, @"// Image: %s\n", asmNameBuf);
            [self lg:@"Dump il2cpp (runtime): %s", [NSString stringWithUTF8String:asmNameBuf]];
            NSMutableDictionary<NSString *, NSMutableString *> *nsBuckets = [NSMutableDictionary dictionary];
            NSMutableArray<NSString *> *nsOrder = [NSMutableArray array];
            for (uint32_t ti = 0; ti < typeCount; ti++) {
                if (self.dmpCancel) break;
                uintptr_t clsPtr = 0;
                if (!zRdPtr(typesPtr + (uintptr_t)ti * 8, &clsPtr)) continue;
                if (!zPtrReadableN(clsPtr, 32)) continue;
                uint32_t fOff = 0, fcOff = 0, mOff = 0, mcOff = 0;
                if (!zValidateClass(clsPtr, imgCount, &fOff, &fcOff, &mOff, &mcOff)) continue;
                uintptr_t cnPtr = 0, nsPtr = 0;
                if (!zRdPtr(clsPtr + 16, &cnPtr)) continue;
                if (!zRdPtr(clsPtr + 24, &nsPtr)) nsPtr = 0;
                char cnBuf[512], nsBuf[512];
                if (!zCStrReadable(cnPtr, cnBuf, sizeof(cnBuf))) continue;
                if (cnBuf[0] == 0) continue;
                if (nsPtr == 0) nsBuf[0] = 0;
                else if (!zCStrReadable(nsPtr, nsBuf, sizeof(nsBuf))) nsBuf[0] = 0;
                NSString *nsKey = [NSString stringWithUTF8String:nsBuf];
                NSMutableString *bucket = nsBuckets[nsKey];
                if (!bucket) { bucket = [NSMutableString string]; nsBuckets[nsKey] = bucket; [nsOrder addObject:nsKey]; }
                [bucket appendFormat:@"\t// Class: %s.%s\n\tpublic class %s\n\t{\n", nsBuf, cnBuf, cnBuf];
                // Instance size (de phan biet static: offset >= instance_size -> static).
                int32_t instanceSize = 0;
                if (!zRd32(clsPtr + 128, (uint32_t *)&instanceSize)) instanceSize = 0;
                if (instanceSize < 0) instanceSize = 0;
                // Fields
                [bucket appendFormat:@"\t\t// Fields\n"];
                uint16_t fc = 0;
                if (!zRd16(clsPtr + fcOff, &fc)) fc = 0;
                if (fc > 10000) fc = 0;
                uintptr_t fieldsPtr = 0;
                if (!zRdPtr(clsPtr + fOff, &fieldsPtr)) fieldsPtr = 0;
                for (uint16_t fi = 0; fi < fc && fieldsPtr != 0; fi++) {
                    uintptr_t fPtr = fieldsPtr + (uintptr_t)fi * 32; // FieldInfo stride 32
                    if (!zPtrReadableN(fPtr, 32)) continue;
                    uintptr_t fNamePtr = 0, fTypePtr = 0;
                    if (!zRdPtr(fPtr, &fNamePtr)) continue;
                    if (!zRdPtr(fPtr + 8, &fTypePtr)) fTypePtr = 0;
                    char fNameBuf[512];
                    if (!zCStrReadable(fNamePtr, fNameBuf, sizeof(fNameBuf))) continue;
                    if (fNameBuf[0] == 0) continue;
                    char ft[1024];
                    if (fTypePtr != 0) zRuntimeTypeName(fTypePtr, ft, sizeof(ft), 0);
                    else snprintf(ft, sizeof(ft), "?");
                    int32_t off = 0;
                    if (!zRd32(fPtr + 24, (uint32_t *)&off)) {
                        [bucket appendFormat:@"\t\tpublic %s %s; // ?\n", ft, [NSString stringWithUTF8String:fNameBuf]];
                    } else if (off < 0) {
                        [bucket appendFormat:@"\t\tpublic %s %s; // ?\n", ft, [NSString stringWithUTF8String:fNameBuf]];
                    } else if (instanceSize > 0 && off >= instanceSize) {
                        [bucket appendFormat:@"\t\tpublic %s %s; // static\n", ft, [NSString stringWithUTF8String:fNameBuf]];
                    } else {
                        [bucket appendFormat:@"\t\tpublic %s %s; // 0x%x\n", ft, [NSString stringWithUTF8String:fNameBuf], (unsigned)off];
                    }
                    totalFields++;
                }
                [bucket appendFormat:@"\n"];
                // Methods
                [bucket appendFormat:@"\t\t// Methods\n"];
                uint16_t mc = 0;
                if (!zRd16(clsPtr + mcOff, &mc)) mc = 0;
                if (mc > 10000) mc = 0;
                uintptr_t methodsPtr = 0;
                if (!zRdPtr(clsPtr + mOff, &methodsPtr)) methodsPtr = 0;
                for (uint16_t mi = 0; mi < mc && methodsPtr != 0; mi++) {
                    uintptr_t mPtr = 0;
                    if (!zRdPtr(methodsPtr + (uintptr_t)mi * 8, &mPtr)) continue;
                    if (mPtr == 0 || !zPtrReadableN(mPtr, 80)) continue;
                    uintptr_t mNamePtr = 0;
                    if (!zRdPtr(mPtr + 16, &mNamePtr)) continue;
                    char mNameBuf[512];
                    if (!zCStrReadable(mNamePtr, mNameBuf, sizeof(mNameBuf))) continue;
                    if (mNameBuf[0] == 0) continue;
                    uintptr_t retPtr = 0;
                    if (!zRdPtr(mPtr + 32, &retPtr)) retPtr = 0;
                    char rt[1024];
                    if (retPtr != 0) zRuntimeTypeName(retPtr, rt, sizeof(rt), 0);
                    else snprintf(rt, sizeof(rt), "?");
                    NSMutableString *sig = [NSMutableString string];
                    [sig appendFormat:@"%s %s(", rt, [NSString stringWithUTF8String:mNameBuf]];
                    uintptr_t paramsPtr = 0;
                    uint8_t paramCount = 0;
                    if (!zRdPtr(mPtr + 40, &paramsPtr)) paramsPtr = 0;
                    if (!zRd8(mPtr + 74, &paramCount)) paramCount = 0;
                    if (paramCount > 64) paramCount = 64;
                    for (uint8_t pi = 0; pi < paramCount && paramsPtr != 0; pi++) {
                        uintptr_t pPtr = paramsPtr + (uintptr_t)pi * 24; // ParameterInfo stride 24
                        if (!zPtrReadableN(pPtr, 24)) break;
                        uintptr_t pNamePtr = 0, pTypePtr = 0;
                        if (!zRdPtr(pPtr, &pNamePtr)) break;
                        if (!zRdPtr(pPtr + 16, &pTypePtr)) break;
                        char pNameBuf[256];
                        if (!zCStrReadable(pNamePtr, pNameBuf, sizeof(pNameBuf))) break;
                        char pt[1024];
                        if (pTypePtr != 0) zRuntimeTypeName(pTypePtr, pt, sizeof(pt), 0);
                        else snprintf(pt, sizeof(pt), "?");
                        if (pNameBuf[0]) [sig appendFormat:@"%s%s %s", pi ? ", " : "", pt, [NSString stringWithUTF8String:pNameBuf]];
                        else [sig appendFormat:@"%s%s", pi ? ", " : "", pt];
                    }
                    [sig appendString:@")"];
                    uintptr_t methodPtr = 0;
                    if (!zRdPtr(mPtr, &methodPtr)) methodPtr = 0; // MethodInfo.methodPointer tai 0
                    if (methodPtr != 0) {
                        int imgIdx2 = zIC(methodPtr, imgCount);
                        if (imgIdx2 >= 0) {
                            uintptr_t b = 0, e = 0;
                            zIR((uint32_t)imgIdx2, &b, &e);
                            [bucket appendFormat:@"\t\tpublic %@; // 0x%lx\n", sig, (unsigned long)(methodPtr - b)];
                        } else {
                            [bucket appendFormat:@"\t\tpublic %@; // 0x0 (no method pointer)\n", sig];
                            unknownRVA++;
                            if (badIl2cpp) (*badIl2cpp)++;
                        }
                    } else {
                        [bucket appendFormat:@"\t\tpublic %@; // 0x0 (no method pointer)\n", sig];
                        unknownRVA++;
                    }
                    totalMethods++;
                }
                [bucket appendFormat:@"\t}\n\n"];
                totalClasses++;
                if (totalClasses % 500 == 0) [self lg:@"  il2cpp (runtime): %ld classes…", totalClasses];
            }
            NSArray *sortedNs = [nsOrder sortedArrayUsingSelector:@selector(compare:)];
            for (NSString *ns in sortedNs) {
                zAppendStr(w, @"namespace %@\n{\n", ns);
                zAppendObj(w, nsBuckets[ns]);
                zAppendStr(w, @"}\n\n");
            }
        }
        zAppendStr(w, @"// Tong: %ld classes, %ld methods, %ld fields\n", totalClasses, totalMethods, totalFields);
        [self lg:@"il2cpp (runtime) xong: %ld classes, %ld methods, %ld fields, %ld method RVA chua xac dinh", totalClasses, totalMethods, totalFields, unknownRVA];
        return totalClasses > 0 ? YES : NO;
    } @catch (NSException *e) {
        [self lg:@"il2cpp runtime (Path #3) exception: %@", e];
        return NO;
    }
}


// --- Cac method UI chuyen sang day de file chinh < 120KB (chi goi qua @selector) ---
- (void)tP {
    BOOL show = self.panel.hidden;
    if (show && !self.cfgChecked) return; // chua kiem tra update xong -> doi fetch tra ve (hien panel hoac alert update)
    self.userClosedPanel = !show;
    self.panel.hidden = NO;
    if (show) [self fetchCfg]; // mo panel -> lay giao dien moi nhat tren GitHub, co doi thi dung lai ngay
    if (show) {
        self.panel.alpha = 0;
        self.panel.transform = CGAffineTransformMakeScale(0.85, 0.85);
        [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.75 initialSpringVelocity:0.6 options:0 animations:^{
            self.panel.alpha = 1;
            self.panel.transform = CGAffineTransformIdentity;
        } completion:nil];
        // Morph: icon sidebar hien so le, roi nhip morph lien tuc o tab dang chon.
        for (NSInteger k = 0; k < 3; k++) {
            UIImageView *icon = [self sideIconAt:k];
            if (icon) [self morphPop:icon delay:k * 0.08];
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self morphPulse:[self sideIconAt:[self selectedTabIndex]]];
        });
    } else {
        [UIView animateWithDuration:0.22 animations:^{
            self.panel.alpha = 0;
            self.panel.transform = CGAffineTransformMakeScale(0.92, 0.92);
        } completion:^(BOOL f) {
            self.panel.transform = CGAffineTransformIdentity;
            self.panel.hidden = YES;
        }];
    }
}

- (void)eF {
    NSMutableArray<NSURL *> *urls = [NSMutableArray array];
    NSString *docs = [self dD];
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *name in @[zStr(kS20, sizeof(kS20)), zStr(kS21, sizeof(kS21)), zStr(kS22, sizeof(kS22)), zStr(kS23, sizeof(kS23)), zStr(kS35, sizeof(kS35)), zStr(kS36, sizeof(kS36)), zStr(kS37, sizeof(kS37))]) {
        NSString *p = [docs stringByAppendingPathComponent:name];
        if ([fm fileExistsAtPath:p]) [urls addObject:[NSURL fileURLWithPath:p]];
    }
    if (urls.count == 0) {
        [self lg:@"Chưa có file để xuất — bấm Dump lại trước"];
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *picker = nil;
        if (@available(iOS 16.0, *)) {
            picker = [[UIDocumentPickerViewController alloc] initForExportingURLs:urls];
        } else {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            picker = [[UIDocumentPickerViewController alloc] initWithURLs:urls inMode:UIDocumentPickerModeExportToService];
#pragma clang diagnostic pop
        }
        UIViewController *host = self.fW.rootViewController;
        if (host) {
            [host presentViewController:picker animated:YES completion:nil];
            [self lg:@"Đã mở trình chọn — chọn thư mục Tải về"];
        } else {
            [self lg:@"Không mở được trình chọn thư mục"];
        }
    });
}

- (void)dF {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *docs = [self dD];
    [fm removeItemAtPath:[docs stringByAppendingPathComponent:zStr(kS20, sizeof(kS20))] error:nil];
    [fm removeItemAtPath:[docs stringByAppendingPathComponent:zStr(kS21, sizeof(kS21))] error:nil];
    [fm removeItemAtPath:[docs stringByAppendingPathComponent:zStr(kS22, sizeof(kS22))] error:nil];
    [fm removeItemAtPath:[docs stringByAppendingPathComponent:zStr(kS23, sizeof(kS23))] error:nil];
    [fm removeItemAtPath:[docs stringByAppendingPathComponent:zStr(kS35, sizeof(kS35))] error:nil];
    [fm removeItemAtPath:[docs stringByAppendingPathComponent:zStr(kS36, sizeof(kS36))] error:nil];
    [fm removeItemAtPath:[docs stringByAppendingPathComponent:zStr(kS37, sizeof(kS37))] error:nil];
    [fm removeItemAtPath:[docs stringByAppendingPathComponent:zStr(kS38, sizeof(kS38))] error:nil];
    [fm removeItemAtPath:[docs stringByAppendingPathComponent:zStr(kS39, sizeof(kS39))] error:nil];
    [self lg:@"Đã xóa file dump (dump.cs, NexusOffsets.txt, offsets.json, NexusOffsets.h, NexusDiff.txt, global-metadata.dat, UnityFramework)"];
}

// ---------------------------------------------------------------------------
// Xuat co cau truc + so sanh (offsets.json / NexusOffsets.h / NexusDiff.txt)
// ---------------------------------------------------------------------------
// Phan tich dump.cs (streaming tung dong) -> ghi dong thoi:
//  - offsets.json: mang entries {type, member, kind, offset}
//  - NexusOffsets.h: namespace theo class, constexpr uintptr_t
//  - offsets.map: "Type.Member=0x..." moi dong 1 muc (cho Tim kiem + So sanh)
// jsonPath/hPath = nil thi bo qua file tuong ung. Tra ve so muc da xuat.
- (long)buildStructuredFromCs:(NSString *)csPath jsonPath:(NSString *)jsonPath hPath:(NSString *)hPath mapPath:(NSString *)mapPath bundle:(NSString *)bundle {
    ZWriter jW, hW, mW;
    BOOL useJ = jsonPath != nil, useH = hPath != nil, useM = mapPath != nil;
    if (useJ) {
        zWriterOpen(&jW, jsonPath);
        zAppendStr(&jW, @"{\"bundle\":\"%@\",\"date\":\"%@\",\"entries\":[", zJsonEsc(bundle), zJsonEsc([NSDate date].description));
    }
    if (useH) {
        zWriterOpen(&hW, hPath);
        zAppendStr(&hW, @"// NexusOffsets.h — tu dong tao boi NexusOffsetDump, dung xoa tay.\n// bundle: %@ — %@\n#pragma once\n#include <cstdint>\n\nnamespace NexusOffsets {\n\n", bundle, [NSDate date]);
    }
    if (useM) zWriterOpen(&mW, mapPath);
    __block NSString *curClass = nil;
    __block NSString *curIdent = nil;
    __block NSMutableSet<NSString *> *usedIdents = [NSMutableSet set];
    __block BOOL firstEntry = YES;
    __block long count = 0;
    zEachLine(csPath, ^(NSString *line, BOOL *stop) {
        NSRange cr = [line rangeOfString:@"// Class: "];
        if (cr.location != NSNotFound) {
            NSString *full = [[line substringFromIndex:cr.location + cr.length] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if ([full hasPrefix:@"."]) full = [full substringFromIndex:1];
            curClass = full;
            if (useH) {
                if (curIdent) zAppendStr(&hW, @"} // namespace %@\n\n", curIdent);
                curIdent = zSanitizeIdent(full);
                [usedIdents removeAllObjects];
                zAppendStr(&hW, @"namespace %@ {\n", curIdent);
            }
            return;
        }
        if (!curClass) return;
        if (![line containsString:@"public "]) return;
        NSRange hr = [line rangeOfString:@"// 0x"];
        if (hr.location == NSNotFound) return;
        NSUInteger hp = hr.location + hr.length;
        NSUInteger he = hp;
        while (he < line.length) {
            unichar c = [line characterAtIndex:he];
            BOOL hexOk = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F');
            if (!hexOk) break;
            he++;
        }
        if (he == hp) return;
        NSString *hex = [line substringWithRange:NSMakeRange(hp, he - hp)];
        // Doan giua "public " va ";" chua type + ten member (method co "(").
        NSRange pr = [line rangeOfString:@"public "];
        NSRange sr = [line rangeOfString:@";" options:0 range:NSMakeRange(pr.location, line.length - pr.location)];
        if (sr.location == NSNotFound) return;
        NSString *decl = [line substringWithRange:NSMakeRange(pr.location + pr.length, sr.location - (pr.location + pr.length))];
        BOOL isMethod = [decl containsString:@"("];
        NSString *member = nil;
        if (isMethod) {
            NSRange br = [decl rangeOfString:@"("];
            NSString *before = [[decl substringToIndex:br.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            member = [before componentsSeparatedByString:@" "].lastObject;
        } else {
            member = [decl componentsSeparatedByString:@" "].lastObject;
        }
        if (member.length == 0) return;
        // Method khong co con tro (RVA 0 gia) thi bo qua; field offset 0x0 van giu.
        if (isMethod && [line containsString:@"no method pointer"]) return;
        if (useM) zAppendStr(&mW, @"%@.%@=0x%@\n", curClass, member, hex);
        if (useJ) {
            if (!firstEntry) zAppendObj(&jW, @",");
            firstEntry = NO;
            zAppendStr(&jW, @"{\"type\":\"%@\",\"member\":\"%@\",\"kind\":\"%@\",\"offset\":\"0x%@\"}",
                       zJsonEsc(curClass), zJsonEsc(member), isMethod ? @"method" : @"field", hex);
        }
        if (useH) {
            NSString *ident = zSanitizeIdent(member);
            NSString *base = ident;
            int dup = 2;
            while ([usedIdents containsObject:ident]) {
                ident = [NSString stringWithFormat:@"%@_%d", base, dup++];
            }
            [usedIdents addObject:ident];
            zAppendStr(&hW, @"inline constexpr uintptr_t %@ = 0x%@; // %@\n", ident, hex, isMethod ? @"method RVA" : @"field offset");
        }
        count++;
    });
    if (useH) {
        if (curIdent) zAppendStr(&hW, @"} // namespace %@\n", curIdent);
        zAppendStr(&hW, @"\n} // namespace NexusOffsets\n");
        zWriterClose(&hW, hPath, NULL);
    }
    if (useJ) {
        zAppendStr(&jW, @"],\"count\":%ld}\n", count);
        zWriterClose(&jW, jsonPath, NULL);
    }
    if (useM) zWriterClose(&mW, mapPath, NULL);
    return count;
}

// So sanh offsets.map moi voi ban truoc -> NexusDiff.txt (THAY DOI / THEM / XOA)
// + in tom tat vao log. Chay streaming, chi giu 1 tu dien cua ban truoc trong RAM.
- (void)diffMapsNew:(NSString *)newPath prev:(NSString *)prevPath out:(NSString *)outPath {
    NSMutableDictionary<NSString *, NSString *> *old = [NSMutableDictionary dictionary];
    zEachLine(prevPath, ^(NSString *line, BOOL *stop) {
        NSRange eq = [line rangeOfString:@"=" options:NSBackwardsSearch];
        if (eq.location != NSNotFound) old[[line substringToIndex:eq.location]] = [line substringFromIndex:eq.location + 1];
    });
    NSMutableString *chg = [NSMutableString string];
    NSMutableString *add = [NSMutableString string];
    __block long nChg = 0, nAdd = 0;
    zEachLine(newPath, ^(NSString *line, BOOL *stop) {
        NSRange eq = [line rangeOfString:@"=" options:NSBackwardsSearch];
        if (eq.location == NSNotFound) return;
        NSString *key = [line substringToIndex:eq.location];
        NSString *val = [line substringFromIndex:eq.location + 1];
        NSString *oldVal = old[key];
        if (!oldVal) {
            [add appendFormat:@"%@ = %@\n", key, val];
            nAdd++;
        } else {
            if (![oldVal isEqualToString:val]) {
                [chg appendFormat:@"%@ : %@ -> %@\n", key, oldVal, val];
                nChg++;
            }
            [old removeObjectForKey:key];
        }
    });
    NSArray<NSString *> *removedKeys = [old.allKeys sortedArrayUsingSelector:@selector(compare:)];
    ZWriter w;
    zWriterOpen(&w, outPath);
    zAppendStr(&w, @"# NexusDiff — so sanh voi lan dump truoc\n# %@\n# Thay doi: %ld — Them moi: %ld — Da xoa: %lu\n\n", [NSDate date], nChg, nAdd, (unsigned long)removedKeys.count);
    if (nChg == 0 && nAdd == 0 && removedKeys.count == 0) {
        zAppendStr(&w, @"Khong co thay doi nao so voi lan dump truoc.\n");
    } else {
        if (nChg > 0) { zAppendStr(&w, @"## THAY DOI OFFSET (%ld)\n", nChg); zAppendObj(&w, chg); zAppendObj(&w, @"\n"); }
        if (nAdd > 0) { zAppendStr(&w, @"## THEM MOI (%ld)\n", nAdd); zAppendObj(&w, add); zAppendObj(&w, @"\n"); }
        if (removedKeys.count > 0) {
            zAppendStr(&w, @"## DA XOA (%lu)\n", (unsigned long)removedKeys.count);
            for (NSString *k in removedKeys) zAppendStr(&w, @"%@ = %@\n", k, old[k]);
        }
    }
    zWriterClose(&w, outPath, NULL);
    [self lg:@"So sánh lần trước: %ld thay đổi, %ld thêm mới, %lu đã xóa -> NexusDiff.txt", nChg, nAdd, (unsigned long)removedKeys.count];
}

// ---------------------------------------------------------------------------
// Dump
// ---------------------------------------------------------------------------
// Ket thuc background task (dump xong / bi huy / het gio).
