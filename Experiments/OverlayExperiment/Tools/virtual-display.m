// Test tool only: adds a virtual monitor for a while, then removes it by exiting.
// Uses the private CGVirtualDisplay API, which DisplayLink Manager also uses. Never ship this.
// usage: virtual-display <delay s> <seconds, max 60> <width> <height>
#import <AppKit/AppKit.h>

@interface CGVirtualDisplayDescriptor : NSObject
@property (strong) dispatch_queue_t queue;
@property (strong) NSString *name;
@property unsigned int maxPixelsWide, maxPixelsHigh, serialNum, productID, vendorID;
@property CGSize sizeInMillimeters;
@end
@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(unsigned int)w height:(unsigned int)h refreshRate:(double)hz;
@end
@interface CGVirtualDisplaySettings : NSObject
@property (strong) NSArray *modes;
@property unsigned int hiDPI;
@end
@interface CGVirtualDisplay : NSObject
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)d;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)s;
@property (readonly) unsigned int displayID;
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc != 5) { fprintf(stderr, "usage: virtual-display delay seconds width height\n"); return 2; }
        double delay = atof(argv[1]), seconds = MIN(atof(argv[2]), 60);
        unsigned w = atoi(argv[3]), h = atoi(argv[4]);
        [NSThread sleepForTimeInterval:delay];
        CGVirtualDisplayDescriptor *d = [NSClassFromString(@"CGVirtualDisplayDescriptor") new];
        d.queue = dispatch_get_main_queue();
        d.name = @"Overlay Test Display";
        d.maxPixelsWide = w; d.maxPixelsHigh = h;
        d.sizeInMillimeters = CGSizeMake(w * 0.25, h * 0.25);
        d.vendorID = 0x5E5E; d.productID = 0x1234; d.serialNum = w;
        CGVirtualDisplay *display = [[NSClassFromString(@"CGVirtualDisplay") alloc] initWithDescriptor:d];
        CGVirtualDisplaySettings *s = [NSClassFromString(@"CGVirtualDisplaySettings") new];
        s.modes = @[[[NSClassFromString(@"CGVirtualDisplayMode") alloc] initWithWidth:w height:h refreshRate:60]];
        if (!display || ![display applySettings:s]) { fprintf(stderr, "could not create display\n"); return 1; }
        printf("virtual display %u added\n", display.displayID); fflush(stdout);
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
        printf("virtual display %u removed\n", display.displayID);
    }
    return 0;
}
