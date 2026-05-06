#import <AppKit/AppKit.h>

#include <cerrno>
#include <cstdio>
#include <cstdlib>

namespace {

CGFloat U(int size, CGFloat value) {
    return value * static_cast<CGFloat>(size) / 1024.0;
}

NSColor *Color(CGFloat red, CGFloat green, CGFloat blue, CGFloat alpha = 1.0) {
    return [NSColor colorWithCalibratedRed:red green:green blue:blue alpha:alpha];
}

void FillRoundedRect(NSRect rect, CGFloat radius, NSColor *color) {
    [color setFill];
    [[NSBezierPath bezierPathWithRoundedRect:rect xRadius:radius yRadius:radius] fill];
}

void StrokeRoundedRect(NSRect rect, CGFloat radius, CGFloat width, NSColor *color) {
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:rect xRadius:radius yRadius:radius];
    [path setLineWidth:width];
    [color setStroke];
    [path stroke];
}

void DrawKey(NSRect rect, bool accent) {
    const CGFloat radius = rect.size.height * 0.24;
    NSColor *fill = accent ? Color(0.10, 0.45, 0.92) : Color(1.0, 1.0, 1.0, 0.94);
    NSColor *stroke = accent ? Color(0.04, 0.24, 0.58) : Color(0.70, 0.76, 0.84);

    FillRoundedRect(rect, radius, fill);
    StrokeRoundedRect(NSInsetRect(rect, 1.0, 1.0), radius, 2.0, stroke);
}

void DrawIcon(int size) {
    NSRect canvas = NSMakeRect(0, 0, size, size);
    [[NSColor clearColor] setFill];
    NSRectFill(canvas);

    NSRect backgroundRect = NSMakeRect(U(size, 48), U(size, 48), U(size, 928), U(size, 928));
    CGFloat backgroundRadius = U(size, 210);

    [NSGraphicsContext saveGraphicsState];
    NSGradient *backgroundGradient = [[NSGradient alloc] initWithStartingColor:Color(0.12, 0.48, 0.88)
                                                                   endingColor:Color(0.05, 0.28, 0.68)];
    NSBezierPath *background = [NSBezierPath bezierPathWithRoundedRect:backgroundRect
                                                               xRadius:backgroundRadius
                                                               yRadius:backgroundRadius];
    [backgroundGradient drawInBezierPath:background angle:90.0];
    [NSGraphicsContext restoreGraphicsState];

    [NSGraphicsContext saveGraphicsState];
    NSShadow *shadow = [[NSShadow alloc] init];
    [shadow setShadowOffset:NSMakeSize(0, -U(size, 22))];
    [shadow setShadowBlurRadius:U(size, 34)];
    [shadow setShadowColor:Color(0.0, 0.0, 0.0, 0.24)];
    [shadow set];
    FillRoundedRect(NSMakeRect(U(size, 190), U(size, 292), U(size, 644), U(size, 440)),
                    U(size, 78),
                    Color(0.88, 0.92, 0.97));
    [NSGraphicsContext restoreGraphicsState];

    StrokeRoundedRect(NSMakeRect(U(size, 190), U(size, 292), U(size, 644), U(size, 440)),
                      U(size, 78),
                      U(size, 14),
                      Color(0.66, 0.74, 0.84));

    DrawKey(NSMakeRect(U(size, 260), U(size, 582), U(size, 118), U(size, 88)), false);
    DrawKey(NSMakeRect(U(size, 416), U(size, 582), U(size, 118), U(size, 88)), false);
    DrawKey(NSMakeRect(U(size, 572), U(size, 582), U(size, 118), U(size, 88)), false);

    DrawKey(NSMakeRect(U(size, 316), U(size, 450), U(size, 118), U(size, 88)), false);
    DrawKey(NSMakeRect(U(size, 472), U(size, 450), U(size, 118), U(size, 88)), true);
    DrawKey(NSMakeRect(U(size, 628), U(size, 450), U(size, 78), U(size, 88)), false);

    DrawKey(NSMakeRect(U(size, 316), U(size, 330), U(size, 392), U(size, 78)), false);

    StrokeRoundedRect(backgroundRect, backgroundRadius, U(size, 10), Color(1.0, 1.0, 1.0, 0.34));
}

bool ParseSize(const char *text, int *out) {
    if (text == nullptr || out == nullptr || text[0] == '\0') {
        return false;
    }

    char *end = nullptr;
    errno = 0;
    long value = std::strtol(text, &end, 10);
    if (errno != 0 || end == text || *end != '\0' || value <= 0 || value > 4096) {
        return false;
    }

    *out = static_cast<int>(value);
    return true;
}

} // namespace

int main(int argc, char **argv) {
    if (argc != 3) {
        std::fprintf(stderr, "usage: %s output.png size\n", argv[0]);
        return 2;
    }

    int size = 0;
    if (!ParseSize(argv[2], &size)) {
        std::fprintf(stderr, "invalid icon size: %s\n", argv[2]);
        return 2;
    }

    @autoreleasepool {
        NSBitmapImageRep *bitmap =
            [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:nullptr
                                                    pixelsWide:size
                                                    pixelsHigh:size
                                                 bitsPerSample:8
                                               samplesPerPixel:4
                                                      hasAlpha:YES
                                                      isPlanar:NO
                                                colorSpaceName:NSDeviceRGBColorSpace
                                                   bytesPerRow:0
                                                  bitsPerPixel:0];
        if (bitmap == nil) {
            std::fprintf(stderr, "failed to allocate bitmap\n");
            return 1;
        }

        [bitmap setSize:NSMakeSize(size, size)];

        NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:context];
        [context setShouldAntialias:YES];
        [context setImageInterpolation:NSImageInterpolationHigh];
        DrawIcon(size);
        [NSGraphicsContext restoreGraphicsState];

        NSData *png = [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        if (png == nil || ![png writeToFile:@(argv[1]) atomically:YES]) {
            std::fprintf(stderr, "failed to write %s\n", argv[1]);
            return 1;
        }
    }

    return 0;
}
