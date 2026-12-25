// Merge files in one — macOS port of G. Singh's "Merge files in one" 1.2.0
// (C#/WinForms upstream; author emailed port permission to Andrey 2026-12-24).
//
// Line-by-line zip-merge of two open documents: open the dialog on the first
// file, switch to the second file, click back on the dialog, merge. Line N of
// file 1 and line N of file 2 are joined with the upstream sentinel string
// " 3f5456cfsd661lld33dGuid9CA0F324 " (kept byte-for-byte — 15 years of users
// replace it with their separator of choice), and the result opens as a new
// document. "Vorbose Output" (upstream's label, verbatim) swaps the order.

#import <Cocoa/Cocoa.h>
#include "Scintilla.h"
#include "NppPluginInterfaceMac.h"
#include <cstring>
#include <cstdio>
#include <string>
#include <vector>
#include <sys/stat.h>

static const char *kSentinel = " 3f5456cfsd661lld33dGuid9CA0F324 ";

static NppData g_npp;
static FuncItem g_funcItems[3];

static intptr_t sendNpp(uint32_t msg, uintptr_t w = 0, intptr_t l = 0) {
    return g_npp._sendMessage(g_npp._nppHandle, msg, w, l);
}
static uintptr_t currentSciHandle() {
    int which = 0;
    sendNpp(NPPM_GETCURRENTSCINTILLA, 0, (intptr_t)&which);
    return which == 1 ? g_npp._scintillaSecondHandle : g_npp._scintillaMainHandle;
}
static intptr_t sendCurSci(uint32_t msg, uintptr_t w = 0, intptr_t l = 0) {
    return g_npp._sendMessage(currentSciHandle(), msg, w, l);
}

static std::string currentFileName() {
    char buf[1024] = {0};
    sendNpp(NPPM_GETFILENAME, sizeof(buf), (intptr_t)buf);
    return std::string(buf);
}
static std::string currentDocumentText() {
    intptr_t len = sendCurSci(SCI_GETLENGTH);
    std::string s((size_t)len + 1, '\0');
    sendCurSci(SCI_GETTEXT, (uintptr_t)len + 1, (intptr_t)s.data());
    s.resize((size_t)len);
    return s;
}

// WinForms TextBox.Lines semantics: split on CRLF / LF / CR, keeping a
// trailing empty entry when the text ends with a line break.
static std::vector<std::string> splitLines(const std::string &text) {
    std::vector<std::string> out;
    std::string cur;
    for (size_t i = 0; i < text.size(); ++i) {
        char c = text[i];
        if (c == '\r') {
            if (i + 1 < text.size() && text[i + 1] == '\n') ++i;
            out.push_back(cur);
            cur.clear();
        } else if (c == '\n') {
            out.push_back(cur);
            cur.clear();
        } else {
            cur.push_back(c);
        }
    }
    out.push_back(cur);
    return out;
}

// Faithful port of button1_Click: pad file1's lines with one empty line per
// file2 line, merge the first len(file2) pairs with the sentinel, keep any
// unmerged file1 remainder verbatim, join, trim trailing whitespace.
// (Upstream used .NET Regex.Replace(line, "$", sep + other) — plain string
// concatenation, minus .NET's "$n"-substitution quirks on user text.)
std::string mergeTexts(const std::string &text1, const std::string &text2,
                       bool vorbose) {
    std::vector<std::string> lines1 = splitLines(text1);
    std::vector<std::string> lines2 = splitLines(text2);
    size_t len2 = lines2.size();
    std::vector<std::string> padded = lines1;
    padded.resize(lines1.size() + len2);          // countnn appended empties
    size_t k = len2;                              // kmj = min(len1+len2, len2)
    for (size_t i = 0; i < k; ++i) {
        if (vorbose)
            padded[i] = lines2[i] + kSentinel + padded[i];
        else
            padded[i] = padded[i] + kSentinel + lines2[i];
    }
    std::string out;
    for (size_t i = 0; i < padded.size(); ++i) {
        if (i) out += "\n";                       // mac: LF, not WinForms CRLF
        out += padded[i];
    }
    // .NET string.TrimEnd(): strip trailing whitespace
    size_t end = out.find_last_not_of(" \t\r\n\f\v");
    out = end == std::string::npos ? "" : out.substr(0, end + 1);
    return out;
}

// ── dialog ──────────────────────────────────────────────────────────────────
@interface MFOPanelController : NSObject <NSWindowDelegate>
@property(strong) NSPanel *panel;
- (void)refreshSecondFile;
@property(strong) NSTextField *label1;   // first file name
@property(strong) NSTextField *label2;   // second file name
@property(strong) NSTextField *label3;   // "switch to second file" hint
@property(strong) NSButton *vorboseCheck;
@property(strong) NSButton *mergeButton;
@property(copy) NSString *file1Name;
@property(copy) NSString *file1Text;
@property(copy) NSString *file2Text;
@end

static MFOPanelController *g_dlg = nil;

@implementation MFOPanelController

- (instancetype)init {
    if ((self = [super init])) {
        NSPanel *p = [[NSPanel alloc]
            initWithContentRect:NSMakeRect(0, 0, 420, 170)
                      styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                        backing:NSBackingStoreBuffered
                          defer:NO];
        p.title = @"Merge files in one";
        p.releasedWhenClosed = NO;
        p.delegate = self;
        _panel = p;

        auto makeLabel = [](NSString *text) {
            NSTextField *l = [NSTextField labelWithString:text];
            l.translatesAutoresizingMaskIntoConstraints = NO;
            l.lineBreakMode = NSLineBreakByTruncatingMiddle;
            return l;
        };
        _label1 = makeLabel(@"");
        _label1.font = [NSFont boldSystemFontOfSize:[NSFont systemFontSize]];
        _label3 = makeLabel(@"");
        _label3.textColor = [NSColor secondaryLabelColor];
        _label2 = makeLabel(@"");

        _vorboseCheck = [NSButton checkboxWithTitle:@"Vorbose Output" /* upstream label, verbatim */
                                             target:nil action:nil];
        _vorboseCheck.translatesAutoresizingMaskIntoConstraints = NO;

        _mergeButton = [NSButton buttonWithTitle:@"Merge files in one"
                                          target:self action:@selector(mergeClicked:)];
        _mergeButton.translatesAutoresizingMaskIntoConstraints = NO;
        _mergeButton.hidden = YES;
        _mergeButton.keyEquivalent = @"\r";

        NSStackView *stack = [NSStackView stackViewWithViews:@[
            _label1, _label3, _label2, _vorboseCheck, _mergeButton ]];
        stack.orientation = NSUserInterfaceLayoutOrientationVertical;
        stack.alignment = NSLayoutAttributeLeading;
        stack.spacing = 8;
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        [p.contentView addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[
            [stack.leadingAnchor constraintEqualToAnchor:p.contentView.leadingAnchor constant:16],
            [stack.trailingAnchor constraintLessThanOrEqualToAnchor:p.contentView.trailingAnchor constant:-16],
            [stack.topAnchor constraintEqualToAnchor:p.contentView.topAnchor constant:14],
        ]];
    }
    return self;
}

- (void)captureFirstFile {
    self.file1Name = [NSString stringWithUTF8String:currentFileName().c_str()];
    self.file1Text = [NSString stringWithUTF8String:currentDocumentText().c_str()];
    self.file2Text = nil;
    self.label1.stringValue = self.file1Name;
    self.label3.stringValue =
        [NSString stringWithFormat:@"%@ is selected — switch to the second file now,\nthen click this window again.",
                                   self.file1Name];
    self.label3.hidden = NO;
    self.label2.stringValue = @"";
    self.mergeButton.hidden = YES;
}

// Form_Activated parity: when the panel becomes key and a DIFFERENT document
// is current, (re)capture it as the second file and reveal the merge button.
// On this host switching documents does not necessarily move key-window
// status off the panel, so the same refresh also runs on
// NPPN_BUFFERACTIVATED while the panel is visible (refreshSecondFile).
- (void)windowDidBecomeKey:(NSNotification *)note {
    [self refreshSecondFile];
}

- (void)refreshSecondFile {
    std::string cur = currentFileName();
    if (!self.file1Name || cur == std::string(self.file1Name.UTF8String)) {
        if (self.file1Name)
            self.label3.stringValue =
                [NSString stringWithFormat:@"%@ is selected — switch to the second file now,\nthen click this window again.",
                                           self.file1Name];
        return;
    }
    self.label3.hidden = YES;
    self.mergeButton.hidden = NO;
    self.label2.stringValue = [NSString stringWithUTF8String:cur.c_str()];
    self.file2Text = [NSString stringWithUTF8String:currentDocumentText().c_str()];
}

- (void)mergeClicked:(id)sender {
    if (!self.file1Text || !self.file2Text) return;
    std::string out = mergeTexts(self.file1Text.UTF8String, self.file2Text.UTF8String,
                                 self.vorboseCheck.state == NSControlStateValueOn);
    if (out.empty()) return;
    // NPPM_MENUCOMMAND is asynchronous on this host: poll (bounded) for the
    // buffer id to change before writing into "the current document".
    uintptr_t before = (uintptr_t)sendNpp(NPPM_GETCURRENTBUFFERID);
    sendNpp(NPPM_MENUCOMMAND, 0, 41001 /*IDM_FILE_NEW*/);
    std::string text = out;
    __block int tries = 0;
    __block void (^poll)(void) = nil;
    void (^pollImpl)(void) = ^{
        uintptr_t now = (uintptr_t)sendNpp(NPPM_GETCURRENTBUFFERID);
        if (now != before) {
            sendCurSci(SCI_SETTEXT, 0, (intptr_t)text.c_str());
            poll = nil;
            return;
        }
        if (++tries > 40) { poll = nil; return; }   // ~2 s cap
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), poll);
    };
    poll = [pollImpl copy];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), poll);
}

@end

// ── menu commands ───────────────────────────────────────────────────────────
static void cmdMerge() {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!g_dlg) g_dlg = [[MFOPanelController alloc] init];
        [g_dlg captureFirstFile];
        [g_dlg.panel center];
        [g_dlg.panel makeKeyAndOrderFront:nil];
        // becoming key with file1 current just shows the hint — expected
    });
}

static void cmdAbout() {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSAlert *a = [[NSAlert alloc] init];
        a.messageText = @"Merge files in one";
        a.informativeText = @"****** Merge files in one ******\n"
                            @"build by G. Singh\n"
                            @"03-11-2019 build 1.2.0.0\n\n"
                            @"macOS port v1.0.0 (ported with the author's permission).";
        [a runModal];
    });
}

// ── plugin exports ──────────────────────────────────────────────────────────
NPP_EXPORT void setInfo(struct NppData data) { g_npp = data; }
NPP_EXPORT const char *getName(void) { return "Merge files in one"; }

NPP_EXPORT FuncItem *getFuncsArray(int *count) {
    auto setItem = [](int i, const char *name, PFUNCPLUGINCMD fn) {
        memset(&g_funcItems[i], 0, sizeof(FuncItem));
        strncpy(g_funcItems[i]._itemName, name, sizeof(g_funcItems[i]._itemName) - 1);
        g_funcItems[i]._pFunc = fn;
    };
    setItem(0, "Merge files in one", cmdMerge);
    setItem(1, "---", nullptr);
    setItem(2, "About", cmdAbout);
    *count = 3;
    return g_funcItems;
}

NPP_EXPORT void beNotified(SCNotification *scn) {
    if (!scn) return;
    if (scn->nmhdr.code == NPPN_BUFFERACTIVATED && g_dlg && g_dlg.panel.visible) {
        dispatch_async(dispatch_get_main_queue(), ^{ [g_dlg refreshSecondFile]; });
    }
}

NPP_EXPORT intptr_t messageProc(uint32_t, uintptr_t, intptr_t) { return 1; }
