// Offline unit harness for the merge algorithm (WinForms-parity semantics).
//   clang++ -std=c++17 -fobjc-arc -ObjC++ \
//     -I ../../../notepad-plus-plus-macos/src \
//     -I ../../../notepad-plus-plus-macos/scintilla/include \
//     -framework Cocoa ../src/MergeFilesInOne.mm test_merge.mm -o test_merge
#include "../src/MergeFilesInOne.mm"

static int g_checks = 0, g_fails = 0;
#define CHECK(cond, what) do { \
    g_checks++; \
    if (!(cond)) { g_fails++; printf("[FAIL] %s\n", what); } \
    else printf("[PASS] %s\n", what); \
} while (0)

static const char *SEP = " 3f5456cfsd661lld33dGuid9CA0F324 ";

int main() {
    std::string sep = SEP;

    // equal line counts
    CHECK(mergeTexts("a\nb", "1\n2", false) ==
          "a" + sep + "1\nb" + sep + "2", "equal counts, normal order");
    CHECK(mergeTexts("a\nb", "1\n2", true) ==
          "1" + sep + "a\n2" + sep + "b", "equal counts, Vorbose (swapped)");

    // file1 longer: unmerged tail kept verbatim
    CHECK(mergeTexts("a\nb\nc", "1", false) ==
          "a" + sep + "1\nb\nc", "file1 longer keeps tail verbatim");

    // file2 longer: overflow pairs get empty left side (padding semantics)
    CHECK(mergeTexts("a", "1\n2", false) ==
          "a" + sep + "1\n" + sep + "2", "file2 longer pairs with empty file1 lines");
    // TrimEnd also eats the sentinel's own trailing space on the last line
    std::string sepTrimmed = sep.substr(0, sep.size() - 1);
    CHECK(mergeTexts("a", "1\n2", true) ==
          "1" + sep + "a\n2" + sepTrimmed, "file2 longer, Vorbose: sentinel trails (then trimmed)");

    // trailing newline in input makes a trailing empty WinForms line
    CHECK(mergeTexts("a\n", "1\n", false) ==
          "a" + sep + "1\n" + sepTrimmed, "trailing EOLs pair the trailing empty lines (trimmed)");

    // CRLF and CR inputs split like WinForms
    CHECK(mergeTexts("a\r\nb", "1\r2", false) ==
          "a" + sep + "1\nb" + sep + "2", "CRLF/CR inputs");

    // trailing whitespace of the joined result is trimmed (.NET TrimEnd)
    std::string r = mergeTexts("a", "1", false);
    CHECK(r == "a" + sep + "1", "no trailing padding in output");
    CHECK(r.find('\r') == std::string::npos, "LF-only output");

    // empty second file: single empty line pairs once
    CHECK(mergeTexts("a\nb", "", false) == "a" + sep + "\nb",
          "empty file2 = one empty line paired");

    printf("RESULT: %d/%d %s\n", g_checks - g_fails, g_checks,
           g_fails == 0 ? "ALL PASS" : "FAILURES");
    return g_fails == 0 ? 0 : 1;
}
