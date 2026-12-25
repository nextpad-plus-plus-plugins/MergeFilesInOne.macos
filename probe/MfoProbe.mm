// In-app probe for MergeFilesInOne.macos. DO NOT run from the porting fork —
// the orchestrator installs it beside the plugin and drives the panel via AX.
// Log: /tmp/claude-502/cs-probe/mfo-probe.log   Markers: mfo-*
#import <Cocoa/Cocoa.h>
#include "Scintilla.h"
#include "NppPluginInterfaceMac.h"
#include <cstdio>
#include <cstring>
#include <string>
#include <sys/stat.h>

static NppData g_npp;
static FILE *g_log = nullptr;
static int g_fail = 0;

#define DIR_ "/tmp/claude-502/cs-probe"
#define F_A DIR_ "/mfo-a.txt"
#define F_B DIR_ "/mfo-b.txt"
static const char *SEP = " 3f5456cfsd661lld33dGuid9CA0F324 ";

static void P(bool ok, const char *what) {
    if (!ok) g_fail++;
    fprintf(g_log, "[%s] %s\n", ok ? "PASS" : "FAIL", what);
    fflush(g_log);
}
static intptr_t npp(uint32_t msg, uintptr_t w = 0, intptr_t l = 0) {
    return g_npp._sendMessage(g_npp._nppHandle, msg, w, l);
}
static uintptr_t curSci() {
    int which = 0;
    npp(NPPM_GETCURRENTSCINTILLA, 0, (intptr_t)&which);
    return which == 1 ? g_npp._scintillaSecondHandle : g_npp._scintillaMainHandle;
}
static intptr_t sci(uint32_t msg, uintptr_t w = 0, intptr_t l = 0) {
    return g_npp._sendMessage(curSci(), msg, w, l);
}
static std::string curText() {
    intptr_t len = sci(SCI_GETTEXTLENGTH);
    std::string s((size_t)len + 1, '\0');
    sci(SCI_GETTEXT, (uintptr_t)len + 1, (intptr_t)s.data());
    s.resize((size_t)len);
    return s;
}
static void touch(const char *p) { FILE *f = fopen(p, "w"); if (f) fclose(f); }
static bool fileExists(const char *p) { struct stat st{}; return stat(p, &st) == 0; }
static void runStep(int step);
static void next(int step, double delay) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ runStep(step); });
}
static void waitFor(const char *marker, int step, double settle) {
    if (fileExists(marker)) { next(step, settle); return; }
    std::string m(marker);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ waitFor(m.c_str(), step, settle); });
}

static void runStep(int step) {
    switch (step) {
    case 0: {
        g_log = fopen(DIR_ "/mfo-probe.log", "w");
        if (!g_log) return;
        // Fixtures were written by the driver before launch.
        P(npp(NPPM_DOOPEN, 0, (intptr_t)F_A) == 1, "DOOPEN mfo-a.txt (file 1)");
        next(1, 1.0);
        break;
    }
    case 1: {
        // File A is current. Ask the driver to open the plugin panel now
        // (the panel captures the CURRENT doc as file 1).
        touch(DIR_ "/mfo-want-panel");
        waitFor(DIR_ "/mfo-panel-open", 2, 0.8);
        break;
    }
    case 2: {
        // Switch to file B so the panel's next activation captures it.
        P(npp(NPPM_DOOPEN, 0, (intptr_t)F_B) == 1, "DOOPEN mfo-b.txt (file 2)");
        touch(DIR_ "/mfo-want-merge");          // driver: click panel, then Merge
        waitFor(DIR_ "/mfo-merge-done", 3, 1.5);
        break;
    }
    case 3: {
        std::string t = curText();
        fprintf(g_log, "  merged buffer: '%s'\n", t.c_str());
        std::string sep = SEP;
        std::string expect = "a1" + sep + "b1\na2" + sep + "b2\na3";
        P(t == expect, "merged output matches WinForms semantics byte-for-byte");
        P(t.find("3f5456cfsd661lld33dGuid9CA0F324") != std::string::npos,
          "sentinel separator present (upstream contract)");
        sci(SCI_SETSAVEPOINT);
        npp(NPPM_MENUCOMMAND, 0, 41003 /*IDM_FILE_CLOSE*/);   // close merged
        next(4, 0.8);
        break;
    }
    case 4: {
        npp(NPPM_MENUCOMMAND, 0, 41003);  // close B
        next(5, 0.8);
        break;
    }
    case 5: {
        npp(NPPM_MENUCOMMAND, 0, 41003);  // close A
        next(6, 0.8);
        break;
    }
    case 6: {
        fprintf(g_log, "RESULT: %s\n", g_fail == 0 ? "ALL PASS" : "FAILURES");
        fclose(g_log);
        g_log = nullptr;
        touch(DIR_ "/mfo-probe-done");
        break;
    }
    }
}

static void noop(void) {}
static FuncItem g_items[1];

NPP_EXPORT void setInfo(struct NppData d) { g_npp = d; }
NPP_EXPORT const char *getName(void) { return "MfoProbe"; }
NPP_EXPORT FuncItem *getFuncsArray(int *count) {
    strncpy(g_items[0]._itemName, "MfoProbe noop", sizeof(g_items[0]._itemName) - 1);
    g_items[0]._pFunc = noop;
    *count = 1;
    return g_items;
}
NPP_EXPORT void beNotified(SCNotification *n) {
    if (n && n->nmhdr.code == NPPN_READY) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ runStep(0); });
    }
}
NPP_EXPORT intptr_t messageProc(uint32_t, uintptr_t, intptr_t) { return 1; }
