// A sharp (2x) pretend monitor for the screenshot runner, made the main screen. Stays up while it runs.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
@interface CGVirtualDisplayDescriptor : NSObject
@property(retain) dispatch_queue_t queue; @property(retain) NSString *name;
@property unsigned int maxPixelsWide, maxPixelsHigh, productID, vendorID, serialNum;
@property CGSize sizeInMillimeters; @property CGPoint redPrimary, greenPrimary, bluePrimary, whitePoint;
@property(copy) void (^terminationHandler)(id, id);
@end
@interface CGVirtualDisplayMode : NSObject
- (id)initWithWidth:(unsigned int)w height:(unsigned int)h refreshRate:(double)r;
@end
@interface CGVirtualDisplaySettings : NSObject
@property(retain) NSArray *modes; @property unsigned int hiDPI;
@end
@interface CGVirtualDisplay : NSObject
- (id)initWithDescriptor:(id)d; - (BOOL)applySettings:(id)s; @property(readonly) unsigned int displayID;
@end
int main(void) { @autoreleasepool {
  CGVirtualDisplayDescriptor *d = [CGVirtualDisplayDescriptor new];
  d.queue = dispatch_get_main_queue(); d.name = @"Sharp"; d.maxPixelsWide = 3600; d.maxPixelsHigh = 3400;
  d.sizeInMillimeters = CGSizeMake(600, 560); d.productID = 0x1234; d.vendorID = 0x3456; d.serialNum = 1;
  d.redPrimary = CGPointMake(.64, .33); d.greenPrimary = CGPointMake(.30, .60); d.bluePrimary = CGPointMake(.15, .06); d.whitePoint = CGPointMake(.3127, .3290);
  CGVirtualDisplay *v = [[CGVirtualDisplay alloc] initWithDescriptor:d];
  CGVirtualDisplaySettings *s = [CGVirtualDisplaySettings new]; s.hiDPI = 1;
  s.modes = @[[[CGVirtualDisplayMode alloc] initWithWidth:3600 height:3400 refreshRate:60], [[CGVirtualDisplayMode alloc] initWithWidth:1800 height:1700 refreshRate:60]];
  printf("applied %d id %u\n", [v applySettings:s], v.displayID);
  [NSThread sleepForTimeInterval:2];
  CFDictionaryRef o = (__bridge CFDictionaryRef)@{(__bridge NSString *)kCGDisplayShowDuplicateLowResolutionModes: @YES};
  CFArrayRef all = CGDisplayCopyAllDisplayModes(v.displayID, o); CGDisplayModeRef best = NULL;
  for (CFIndex i = 0; all && i < CFArrayGetCount(all); i++) { CGDisplayModeRef m = (CGDisplayModeRef)CFArrayGetValueAtIndex(all, i);
    printf("%zu x %zu px %zu\n", CGDisplayModeGetWidth(m), CGDisplayModeGetHeight(m), CGDisplayModeGetPixelWidth(m));
    if (CGDisplayModeGetWidth(m) == 1800 && CGDisplayModeGetPixelWidth(m) == 3600) best = m; }
  uint32_t n = 0; CGDirectDisplayID ids[8]; CGGetOnlineDisplayList(8, ids, &n);
  CGDisplayConfigRef c; CGBeginDisplayConfiguration(&c);
  if (best) CGConfigureDisplayWithDisplayMode(c, v.displayID, best, NULL);
  CGConfigureDisplayOrigin(c, v.displayID, 0, 0);
  for (uint32_t i = 0; i < n; i++) if (ids[i] != v.displayID) CGConfigureDisplayOrigin(c, ids[i], 1800, 0);
  printf("config %d main %u\n", CGCompleteDisplayConfiguration(c, kCGConfigureForSession), CGMainDisplayID()); fflush(stdout);
  [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1200]];
} return 0; }
