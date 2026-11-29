// macos-input-sources: turns on macOS input sources by id, through the Text
// Input Sources API (what System Settings > Keyboard > Input Sources does), so
// they show in the menu at once, without a logout. Only adds: a source already
// on, or one the user added by hand, is left as it is.
//
//   macos-input-sources enable ID...   turn these on (an input mode's input
//                                      method is turned on first)
//   macos-input-sources list           every installed keyboard source:
//                                      "on|off<TAB>id<TAB>name"
//
// Exit 0 when every id is on afterwards, 1 when one is unknown or refused.
#include <Carbon/Carbon.h>
#include <stdio.h>
#include <string.h>

static char *str(CFStringRef s, char *buf, size_t len) {
  buf[0] = 0;
  if (s) CFStringGetCString(s, buf, (CFIndex)len, kCFStringEncodingUTF8);
  return buf;
}

static int is_on(TISInputSourceRef src) {
  CFBooleanRef on = TISGetInputSourceProperty(src, kTISPropertyInputSourceIsEnabled);
  return on && CFBooleanGetValue(on);
}

// The installed sources matching one property, enabled or not.
static CFArrayRef find(CFStringRef key, CFStringRef value, CFStringRef type) {
  const void *keys[2] = {key, kTISPropertyInputSourceType};
  const void *values[2] = {value, type};
  CFDictionaryRef filter = CFDictionaryCreate(NULL, keys, values, type ? 2 : 1,
                                              &kCFTypeDictionaryKeyCallBacks,
                                              &kCFTypeDictionaryValueCallBacks);
  CFArrayRef list = TISCreateInputSourceList(filter, true);
  CFRelease(filter);
  return list;
}

static int turn_on(TISInputSourceRef src, const char *what) {
  if (is_on(src)) return 0;
  OSStatus st = TISEnableInputSource(src);
  if (st != noErr) {
    fprintf(stderr, "macos-input-sources: %s: refused (%d)\n", what, (int)st);
    return 1;
  }
  printf("turned on %s\n", what);
  return 0;
}

static int enable(const char *id) {
  CFStringRef cid = CFStringCreateWithCString(NULL, id, kCFStringEncodingUTF8);
  CFArrayRef list = find(kTISPropertyInputSourceID, cid, NULL);
  CFRelease(cid);
  if (!list || CFArrayGetCount(list) == 0) {
    fprintf(stderr, "macos-input-sources: no input source %s (see `macos-input-sources list`)\n", id);
    if (list) CFRelease(list);
    return 1;
  }
  TISInputSourceRef src = (TISInputSourceRef)CFArrayGetValueAtIndex(list, 0);
  int failed = 0;
  // An input mode (Japanese's Hiragana) can only be on with its input method.
  CFStringRef type = TISGetInputSourceProperty(src, kTISPropertyInputSourceType);
  CFStringRef bundle = TISGetInputSourceProperty(src, kTISPropertyBundleID);
  if (type && bundle && CFEqual(type, kTISTypeKeyboardInputMode)) {
    CFArrayRef parents = find(kTISPropertyBundleID, bundle, kTISTypeKeyboardInputMethodModeEnabled);
    if (parents && CFArrayGetCount(parents) > 0) {
      char buf[256];
      TISInputSourceRef parent = (TISInputSourceRef)CFArrayGetValueAtIndex(parents, 0);
      failed |= turn_on(parent, str(TISGetInputSourceProperty(parent, kTISPropertyInputSourceID), buf, sizeof buf));
    }
    if (parents) CFRelease(parents);
  }
  failed |= turn_on(src, id);
  CFRelease(list);
  return failed;
}

static int list_all(void) {
  CFArrayRef list = find(kTISPropertyInputSourceCategory, kTISCategoryKeyboardInputSource, NULL);
  if (!list) return 1;
  for (CFIndex i = 0; i < CFArrayGetCount(list); i++) {
    TISInputSourceRef src = (TISInputSourceRef)CFArrayGetValueAtIndex(list, i);
    char id[256], name[256];
    printf("%s\t%s\t%s\n", is_on(src) ? "on" : "off",
           str(TISGetInputSourceProperty(src, kTISPropertyInputSourceID), id, sizeof id),
           str(TISGetInputSourceProperty(src, kTISPropertyLocalizedName), name, sizeof name));
  }
  CFRelease(list);
  return 0;
}

int main(int argc, char **argv) {
  if (argc == 2 && strcmp(argv[1], "list") == 0) return list_all();
  if (argc >= 3 && strcmp(argv[1], "enable") == 0) {
    int failed = 0;
    for (int i = 2; i < argc; i++) failed |= enable(argv[i]);
    return failed;
  }
  fprintf(stderr, "usage: macos-input-sources enable ID... | list\n");
  return 2;
}
