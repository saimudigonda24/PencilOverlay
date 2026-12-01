#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#import <ApplicationServices/ApplicationServices.h>

typedef NS_ENUM(NSInteger, ToolType) {
    ToolTypeHighlighter = 0,
    ToolTypePen = 1,
    ToolTypeEraser = 2
};

typedef NS_ENUM(NSInteger, InputMode) {
    InputModeAuto = 0,       // Apple Pencil draws, Mac trackpad/mouse controls
    InputModeDraw = 1,       // Always draw
    InputModeMacControl = 2  // Always pass-through
};

@interface StrokePoint : NSObject
@property (nonatomic) NSPoint point;
@property (nonatomic) CGFloat pressure;
@end

@implementation StrokePoint
@end

@interface Stroke : NSObject
@property (nonatomic, strong) NSMutableArray<StrokePoint *> *points;
@property (nonatomic, strong) NSColor *color;
@property (nonatomic) CGFloat baseWidth;
@property (nonatomic) BOOL isHighlighter;
@property (nonatomic) BOOL isEraser;
@end

@implementation Stroke
- (instancetype)init {
    if (self = [super init]) {
        _points = [NSMutableArray array];
    }
    return self;
}
@end

@interface CanvasView : NSView
@property (nonatomic, strong) NSMutableArray<Stroke *> *strokes;
@property (nonatomic, strong) Stroke *currentStroke;
@property (nonatomic) ToolType activeTool;
@property (nonatomic, strong) NSColor *activeColor;
@property (nonatomic) CGFloat penWidth;
@property (nonatomic) CGFloat highlighterWidth;
@property (nonatomic) CGFloat eraserWidth;
@property (nonatomic, copy) void (^onNonTabletEvent)(void);
- (void)undo;
- (void)clearAll;
@end

@implementation CanvasView

- (instancetype)initWithFrame:(NSRect)frameRect {
    if (self = [super initWithFrame:frameRect]) {
        _strokes = [NSMutableArray array];
        _activeTool = ToolTypeHighlighter;
        _activeColor = [NSColor colorWithCalibratedRed:1.0 green:0.90 blue:0.10 alpha:1.0];
        _penWidth = 3.5;
        _highlighterWidth = 22.0;
        _eraserWidth = 26.0;
    }
    return self;
}

- (BOOL)isFlipped { return NO; }

- (CGPathRef)newSmoothPathFromPoints:(NSArray<StrokePoint *> *)pts {
    CGMutablePathRef path = CGPathCreateMutable();
    if (pts.count == 0) return path;

    NSPoint first = pts[0].point;
    CGPathMoveToPoint(path, NULL, first.x, first.y);

    if (pts.count == 1) {
        CGPathAddLineToPoint(path, NULL, first.x + 0.1, first.y + 0.1);
        return path;
    }
    if (pts.count == 2) {
        NSPoint p1 = pts[1].point;
        CGPathAddLineToPoint(path, NULL, p1.x, p1.y);
        return path;
    }

    for (NSUInteger i = 1; i < pts.count - 1; i++) {
        NSPoint curr = pts[i].point;
        NSPoint next = pts[i + 1].point;
        NSPoint mid = NSMakePoint((curr.x + next.x) * 0.5, (curr.y + next.y) * 0.5);
        CGPathAddQuadCurveToPoint(path, NULL, curr.x, curr.y, mid.x, mid.y);
    }
    NSPoint last = pts.lastObject.point;
    CGPathAddLineToPoint(path, NULL, last.x, last.y);
    return path;
}

- (void)drawStroke:(Stroke *)stroke inContext:(CGContextRef)ctx {
    if (stroke.points.count == 0) return;

    CGContextSaveGState(ctx);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);

    if (stroke.isEraser) {
        CGContextSetBlendMode(ctx, kCGBlendModeClear);
        CGContextSetStrokeColorWithColor(ctx, [NSColor clearColor].CGColor);
        CGContextSetLineWidth(ctx, stroke.baseWidth);
        CGPathRef path = [self newSmoothPathFromPoints:stroke.points];
        CGContextAddPath(ctx, path);
        CGContextStrokePath(ctx);
        CGPathRelease(path);
        CGContextRestoreGState(ctx);
        return;
    }

    if (stroke.isHighlighter) {
        CGContextSetBlendMode(ctx, kCGBlendModeNormal);
        CGColorRef col = [stroke.color colorWithAlphaComponent:0.38].CGColor;
        CGContextSetStrokeColorWithColor(ctx, col);
        CGContextSetLineWidth(ctx, stroke.baseWidth);
        CGContextSetLineCap(ctx, kCGLineCapSquare);
        CGPathRef path = [self newSmoothPathFromPoints:stroke.points];
        CGContextAddPath(ctx, path);
        CGContextStrokePath(ctx);
        CGPathRelease(path);
        CGContextRestoreGState(ctx);
        return;
    }

    CGContextSetBlendMode(ctx, kCGBlendModeNormal);
    CGContextSetStrokeColorWithColor(ctx, stroke.color.CGColor);

    if (stroke.points.count == 1) {
        StrokePoint *sp = stroke.points[0];
        CGFloat r = MAX(1.0, stroke.baseWidth * MAX(0.4, sp.pressure) * 0.5);
        CGContextSetFillColorWithColor(ctx, stroke.color.CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(sp.point.x - r, sp.point.y - r, r * 2.0, r * 2.0));
        CGContextRestoreGState(ctx);
        return;
    }

    for (NSUInteger i = 1; i < stroke.points.count; i++) {
        StrokePoint *p0 = stroke.points[i - 1];
        StrokePoint *p1 = stroke.points[i];
        CGFloat avgPressure = (p0.pressure + p1.pressure) * 0.5;
        CGFloat width = MAX(1.2, stroke.baseWidth * (0.45 + 0.9 * avgPressure));
        CGContextSetLineWidth(ctx, width);
        CGContextBeginPath(ctx);
        CGContextMoveToPoint(ctx, p0.point.x, p0.point.y);
        CGContextAddLineToPoint(ctx, p1.point.x, p1.point.y);
        CGContextStrokePath(ctx);
    }

    CGContextRestoreGState(ctx);
}

- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];
    CGContextRef ctx = [NSGraphicsContext currentContext].CGContext;
    if (!ctx) return;

    CGContextBeginTransparencyLayer(ctx, NULL);
    for (Stroke *s in self.strokes) {
        [self drawStroke:s inContext:ctx];
    }
    if (self.currentStroke) {
        [self drawStroke:self.currentStroke inContext:ctx];
    }
    CGContextEndTransparencyLayer(ctx);
}

- (void)scrollWheel:(NSEvent *)event {
    (void)event;
    if (self.onNonTabletEvent) {
        self.onNonTabletEvent();
    }
}

- (void)mouseDown:(NSEvent *)event {
    NSPoint loc = [self convertPoint:event.locationInWindow fromView:nil];
    CGFloat pressure = event.pressure > 0 ? event.pressure : 0.7;

    Stroke *s = [[Stroke alloc] init];
    s.color = self.activeColor;
    s.isHighlighter = (self.activeTool == ToolTypeHighlighter);
    s.isEraser = (self.activeTool == ToolTypeEraser);
    if (self.activeTool == ToolTypeHighlighter) s.baseWidth = self.highlighterWidth;
    else if (self.activeTool == ToolTypePen) s.baseWidth = self.penWidth;
    else s.baseWidth = self.eraserWidth;

    StrokePoint *sp = [[StrokePoint alloc] init];
    sp.point = loc;
    sp.pressure = pressure;
    [s.points addObject:sp];

    self.currentStroke = s;
    [self setNeedsDisplay:YES];
}

- (void)mouseDragged:(NSEvent *)event {
    if (!self.currentStroke) return;
    NSPoint loc = [self convertPoint:event.locationInWindow fromView:nil];
    CGFloat pressure = event.pressure > 0 ? event.pressure : 0.7;

    StrokePoint *sp = [[StrokePoint alloc] init];
    sp.point = loc;
    sp.pressure = pressure;
    [self.currentStroke.points addObject:sp];
    [self setNeedsDisplay:YES];
}

- (void)mouseUp:(NSEvent *)event {
    (void)event;
    if (!self.currentStroke) return;
    [self.strokes addObject:self.currentStroke];
    self.currentStroke = nil;
    [self setNeedsDisplay:YES];
}

- (void)undo {
    if (self.strokes.count == 0) return;
    [self.strokes removeLastObject];
    [self setNeedsDisplay:YES];
}

- (void)clearAll {
    [self.strokes removeAllObjects];
    self.currentStroke = nil;
    [self setNeedsDisplay:YES];
}

@end

@interface OverlayWindow : NSWindow
@property (nonatomic, strong) CanvasView *canvasView;
- (instancetype)initWithScreen:(NSScreen *)screen;
@end

@implementation OverlayWindow
- (instancetype)initWithScreen:(NSScreen *)screen {
    if (self = [super initWithContentRect:screen.frame
                                 styleMask:NSWindowStyleMaskBorderless
                                   backing:NSBackingStoreBuffered
                                     defer:NO]) {
        _canvasView = [[CanvasView alloc] initWithFrame:NSMakeRect(0, 0, screen.frame.size.width, screen.frame.size.height)];
        self.level = NSScreenSaverWindowLevel;
        self.backgroundColor = [NSColor clearColor];
        self.opaque = NO;
        self.hasShadow = NO;
        self.ignoresMouseEvents = YES;
        self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorStationary;
        self.contentView = _canvasView;
    }
    return self;
}
@end

@interface ToolbarPanel : NSPanel
@end

@implementation ToolbarPanel
- (instancetype)initWithContentRect:(NSRect)contentRect {
    if (self = [super initWithContentRect:contentRect
                                 styleMask:NSWindowStyleMaskNonactivatingPanel | NSWindowStyleMaskBorderless
                                   backing:NSBackingStoreBuffered
                                     defer:NO]) {
        self.level = NSScreenSaverWindowLevel + 1;
        self.floatingPanel = YES;
        self.backgroundColor = [NSColor clearColor];
        self.opaque = NO;
        self.hasShadow = YES;
        self.movableByWindowBackground = YES;
        self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorStationary;
    }
    return self;
}
@end

@interface AppDelegate : NSObject <NSApplicationDelegate>
@property (nonatomic, strong) NSStatusItem *statusItem;
@property (nonatomic, strong) NSMutableArray<OverlayWindow *> *overlayWindows;
@property (nonatomic, strong) ToolbarPanel *toolbarPanel;
@property (nonatomic) InputMode inputMode;
@property (nonatomic) BOOL pencilActiveInAuto;
@property (nonatomic) BOOL secondScreenOnly;
@property (nonatomic) ToolType currentTool;
@property (nonatomic, strong) NSColor *currentColor;
@property (nonatomic, strong) NSArray<NSColor *> *palette;
@property (nonatomic, strong) NSButton *modeButton;
@property (nonatomic, strong) NSButton *highlighterBtn;
@property (nonatomic, strong) NSButton *penBtn;
@property (nonatomic, strong) NSButton *eraserBtn;
@property (nonatomic, strong) NSMenuItem *secondScreenMenuItem;
@property (nonatomic, strong) NSMutableArray<NSButton *> *colorButtons;
@property (nonatomic, strong) id globalMonitor;
@property (nonatomic, strong) id localMonitor;
- (void)cycleInputMode;
- (void)clearAll;
- (void)quitApp;
@end

static OSStatus HotKeyHandler(EventHandlerCallRef nextHandler, EventRef theEvent, void *userData) {
    (void)nextHandler;
    AppDelegate *delegate = (__bridge AppDelegate *)userData;
    EventHotKeyID hkID;
    GetEventParameter(theEvent, kEventParamDirectObject, typeEventHotKeyID, NULL, sizeof(hkID), NULL, &hkID);
    dispatch_async(dispatch_get_main_queue(), ^{
        if (hkID.id == 1) {
            [delegate cycleInputMode];
        } else if (hkID.id == 2) {
            [delegate clearAll];
        } else if (hkID.id == 3) {
            [delegate quitApp];
        }
    });
    return noErr;
}

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    self.overlayWindows = [NSMutableArray array];
    self.colorButtons = [NSMutableArray array];
    self.inputMode = InputModeAuto;
    self.pencilActiveInAuto = NO;
    self.secondScreenOnly = NO; // Works in Mirror mode AND Extend mode
    self.currentTool = ToolTypeHighlighter;
    self.palette = @[
        [NSColor colorWithCalibratedRed:1.00 green:0.90 blue:0.10 alpha:1.0],
        [NSColor colorWithCalibratedRed:1.00 green:0.35 blue:0.65 alpha:1.0],
        [NSColor colorWithCalibratedRed:0.25 green:0.88 blue:0.45 alpha:1.0],
        [NSColor colorWithCalibratedRed:0.20 green:0.65 blue:1.00 alpha:1.0],
        [NSColor colorWithCalibratedRed:0.96 green:0.25 blue:0.22 alpha:1.0],
        [NSColor colorWithCalibratedRed:0.10 green:0.10 blue:0.12 alpha:1.0]
    ];
    self.currentColor = self.palette[0];

    // Prompt Accessibility permission if needed for Auto Pencil vs Mac Trackpad detection
    NSDictionary *opts = @{ (__bridge NSString *)kAXTrustedCheckOptionPrompt : @YES };
    AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)opts);

    [self setupStatusItem];
    [self setupOverlayWindows];
    [self setupToolbar];
    [self setupEventMonitors];
    [self registerHotKeys];
    [self updateUIState];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(screensChanged)
                                                 name:NSApplicationDidChangeScreenParametersNotification
                                               object:nil];
}

- (NSArray<NSScreen *> *)targetScreens {
    NSArray<NSScreen *> *all = [NSScreen screens];
    if (self.secondScreenOnly && all.count > 1) {
        return [all subarrayWithRange:NSMakeRange(1, all.count - 1)];
    }
    return all;
}

- (void)screensChanged {
    for (OverlayWindow *w in self.overlayWindows) {
        [w orderOut:nil];
    }
    [self.overlayWindows removeAllObjects];
    [self setupOverlayWindows];
    [self positionToolbarOnTargetScreen];
    [self updateUIState];
}

- (void)setupStatusItem {
    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    if (@available(macOS 11.0, *)) {
        self.statusItem.button.image = [NSImage imageWithSystemSymbolName:@"pencil.tip.crop.circle" accessibilityDescription:@"PencilOverlay"];
    } else {
        self.statusItem.button.title = @"✎";
    }

    NSMenu *menu = [[NSMenu alloc] init];
    [menu addItemWithTitle:@"Cycle Mode: Auto / Draw / Mac (⌘⇧A)" action:@selector(cycleInputMode) keyEquivalent:@""];
    self.secondScreenMenuItem = [[NSMenuItem alloc] initWithTitle:@"Second Screen Only (Extend Mode)" action:@selector(toggleSecondScreenOnly) keyEquivalent:@""];
    self.secondScreenMenuItem.state = self.secondScreenOnly ? NSControlStateValueOn : NSControlStateValueOff;
    [menu addItem:self.secondScreenMenuItem];
    [menu addItemWithTitle:@"Show / Hide Toolbar" action:@selector(toggleToolbar) keyEquivalent:@""];
    [menu addItemWithTitle:@"Undo Last Stroke" action:@selector(undoStroke) keyEquivalent:@""];
    [menu addItemWithTitle:@"Clear All (⌘⇧X)" action:@selector(clearAll) keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"Quit PencilOverlay (⌘⇧Q)" action:@selector(quitApp) keyEquivalent:@"q"];
    self.statusItem.menu = menu;
}

- (void)setupOverlayWindows {
    __weak typeof(self) weakSelf = self;
    for (NSScreen *screen in [self targetScreens]) {
        OverlayWindow *win = [[OverlayWindow alloc] initWithScreen:screen];
        win.canvasView.activeTool = self.currentTool;
        win.canvasView.activeColor = self.currentColor;
        win.canvasView.onNonTabletEvent = ^{
            if (weakSelf.inputMode == InputModeAuto && weakSelf.pencilActiveInAuto) {
                weakSelf.pencilActiveInAuto = NO;
                [weakSelf updateOverlayMouseAcceptance];
            }
        };
        [win orderFrontRegardless];
        [self.overlayWindows addObject:win];
    }
}

- (BOOL)isTabletEvent:(NSEvent *)event {
    if (event.type == NSEventTypeTabletProximity || event.type == NSEventTypeTabletPoint) {
        return YES;
    }
    if (event.subtype == NSEventSubtypeTabletPoint || event.subtype == NSEventSubtypeTabletProximity) {
        return YES;
    }
    return NO;
}

- (void)handleEventForAutoMode:(NSEvent *)event {
    if (self.inputMode != InputModeAuto) return;

    if (event.type == NSEventTypeTabletProximity) {
        BOOL entering = event.isEnteringProximity;
        if (self.pencilActiveInAuto != entering) {
            self.pencilActiveInAuto = entering;
            [self updateOverlayMouseAcceptance];
        }
        return;
    }

    if ([self isTabletEvent:event]) {
        if (!self.pencilActiveInAuto) {
            self.pencilActiveInAuto = YES;
            [self updateOverlayMouseAcceptance];
        }
        return;
    }

    if (event.type == NSEventTypeScrollWheel ||
        event.type == NSEventTypeLeftMouseDown ||
        event.type == NSEventTypeRightMouseDown ||
        event.type == NSEventTypeMouseMoved) {
        if (self.pencilActiveInAuto) {
            self.pencilActiveInAuto = NO;
            [self updateOverlayMouseAcceptance];
        }
    }
}

- (void)setupEventMonitors {
    NSEventMask mask = NSEventMaskTabletProximity |
                       NSEventMaskTabletPoint |
                       NSEventMaskLeftMouseDown |
                       NSEventMaskRightMouseDown |
                       NSEventMaskMouseMoved |
                       NSEventMaskScrollWheel;

    __weak typeof(self) weakSelf = self;
    self.globalMonitor = [NSEvent addGlobalMonitorForEventsMatchingMask:mask handler:^(NSEvent * _Nonnull event) {
        [weakSelf handleEventForAutoMode:event];
    }];

    self.localMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:mask handler:^NSEvent * _Nullable(NSEvent * _Nonnull event) {
        [weakSelf handleEventForAutoMode:event];
        return event;
    }];
}

- (NSView *)makeDivider {
    NSView *div = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 1, 22)];
    div.wantsLayer = YES;
    div.layer.backgroundColor = [[NSColor whiteColor] colorWithAlphaComponent:0.2].CGColor;
    [div.widthAnchor constraintEqualToConstant:1].active = YES;
    [div.heightAnchor constraintEqualToConstant:22].active = YES;
    return div;
}

- (NSButton *)makeToolButtonWithSymbol:(NSString *)symbol fallback:(NSString *)fallback tooltip:(NSString *)tooltip action:(SEL)action {
    NSButton *btn = [[NSButton alloc] init];
    if (@available(macOS 11.0, *)) {
        btn.image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:tooltip];
    } else {
        btn.title = fallback;
    }
    btn.bezelStyle = NSBezelStyleRecessed;
    btn.bordered = YES;
    btn.toolTip = tooltip;
    btn.target = self;
    btn.action = action;
    [btn.widthAnchor constraintEqualToConstant:28].active = YES;
    [btn.heightAnchor constraintEqualToConstant:28].active = YES;
    return btn;
}

- (void)positionToolbarOnTargetScreen {
    if (!self.toolbarPanel) return;
    NSArray<NSScreen *> *targets = [self targetScreens];
    NSScreen *target = targets.firstObject ?: [NSScreen mainScreen];
    NSRect frame = target ? target.visibleFrame : NSMakeRect(0, 0, 1200, 800);
    CGFloat width = self.toolbarPanel.frame.size.width;
    NSPoint origin = NSMakePoint(NSMidX(frame) - width / 2.0, NSMinY(frame) + 28.0);
    [self.toolbarPanel setFrameOrigin:origin];
}

- (void)setupToolbar {
    CGFloat width = 560;
    CGFloat height = 46;
    NSArray<NSScreen *> *targets = [self targetScreens];
    NSScreen *target = targets.firstObject ?: [NSScreen mainScreen];
    NSRect mainFrame = target ? target.visibleFrame : NSMakeRect(0, 0, 1200, 800);
    NSPoint origin = NSMakePoint(NSMidX(mainFrame) - width / 2.0, NSMinY(mainFrame) + 28.0);

    self.toolbarPanel = [[ToolbarPanel alloc] initWithContentRect:NSMakeRect(origin.x, origin.y, width, height)];

    NSVisualEffectView *container = [[NSVisualEffectView alloc] initWithFrame:NSMakeRect(0, 0, width, height)];
    container.material = NSVisualEffectMaterialHUDWindow;
    container.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    container.state = NSVisualEffectStateActive;
    container.wantsLayer = YES;
    container.layer.cornerRadius = 14.0;
    container.layer.borderWidth = 1.0;
    container.layer.borderColor = [[NSColor whiteColor] colorWithAlphaComponent:0.18].CGColor;

    NSStackView *stack = [[NSStackView alloc] initWithFrame:NSInsetRect(container.bounds, 10, 6)];
    stack.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    stack.alignment = NSLayoutAttributeCenterY;
    stack.spacing = 6;

    self.modeButton = [NSButton buttonWithTitle:@"Auto: Pencil" target:self action:@selector(cycleInputMode)];
    self.modeButton.bezelStyle = NSBezelStyleRounded;
    self.modeButton.font = [NSFont systemFontOfSize:12 weight:NSFontWeightSemibold];
    [self.modeButton setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
    [stack addArrangedSubview:self.modeButton];

    [stack addArrangedSubview:[self makeDivider]];

    self.highlighterBtn = [self makeToolButtonWithSymbol:@"highlighter" fallback:@"H" tooltip:@"Highlighter" action:@selector(selectHighlighter)];
    self.penBtn = [self makeToolButtonWithSymbol:@"pencil.tip" fallback:@"P" tooltip:@"Pen" action:@selector(selectPen)];
    self.eraserBtn = [self makeToolButtonWithSymbol:@"eraser" fallback:@"E" tooltip:@"Eraser" action:@selector(selectEraser)];

    [stack addArrangedSubview:self.highlighterBtn];
    [stack addArrangedSubview:self.penBtn];
    [stack addArrangedSubview:self.eraserBtn];

    [stack addArrangedSubview:[self makeDivider]];

    for (NSUInteger i = 0; i < self.palette.count; i++) {
        NSColor *col = self.palette[i];
        NSButton *btn = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 20, 20)];
        btn.title = @"";
        btn.bordered = NO;
        btn.wantsLayer = YES;
        btn.layer.backgroundColor = col.CGColor;
        btn.layer.cornerRadius = 10.0;
        btn.layer.borderWidth = 2.0;
        btn.layer.borderColor = [NSColor clearColor].CGColor;
        btn.tag = (NSInteger)i;
        btn.target = self;
        btn.action = @selector(selectColor:);
        [btn.widthAnchor constraintEqualToConstant:20].active = YES;
        [btn.heightAnchor constraintEqualToConstant:20].active = YES;
        [self.colorButtons addObject:btn];
        [stack addArrangedSubview:btn];
    }

    [stack addArrangedSubview:[self makeDivider]];

    NSButton *undoBtn = [self makeToolButtonWithSymbol:@"arrow.uturn.backward" fallback:@"↩" tooltip:@"Undo" action:@selector(undoStroke)];
    NSButton *clearBtn = [self makeToolButtonWithSymbol:@"trash" fallback:@"🗑" tooltip:@"Clear All (⌘⇧X)" action:@selector(clearAll)];
    NSButton *snapBtn = [self makeToolButtonWithSymbol:@"camera" fallback:@"📷" tooltip:@"Copy Screenshot to Clipboard" action:@selector(copyScreenshot)];
    NSButton *quitBtn = [self makeToolButtonWithSymbol:@"xmark.circle.fill" fallback:@"✕" tooltip:@"Quit PencilOverlay (⌘⇧Q)" action:@selector(quitApp)];
    if (@available(macOS 10.14, *)) {
        quitBtn.contentTintColor = [NSColor systemRedColor];
    }

    [stack addArrangedSubview:undoBtn];
    [stack addArrangedSubview:clearBtn];
    [stack addArrangedSubview:snapBtn];
    [stack addArrangedSubview:quitBtn];

    [container addSubview:stack];
    self.toolbarPanel.contentView = container;
    [self.toolbarPanel orderFrontRegardless];
}

- (void)cycleInputMode {
    if (self.inputMode == InputModeAuto) {
        self.inputMode = InputModeDraw;
    } else if (self.inputMode == InputModeDraw) {
        self.inputMode = InputModeMacControl;
    } else {
        self.inputMode = InputModeAuto;
    }
    self.pencilActiveInAuto = NO;
    [self updateUIState];
}

- (void)toggleSecondScreenOnly {
    self.secondScreenOnly = !self.secondScreenOnly;
    self.secondScreenMenuItem.state = self.secondScreenOnly ? NSControlStateValueOn : NSControlStateValueOff;
    [self screensChanged];
}

- (void)toggleToolbar {
    if (self.toolbarPanel.isVisible) {
        [self.toolbarPanel orderOut:nil];
    } else {
        [self.toolbarPanel orderFrontRegardless];
    }
}

- (void)selectHighlighter {
    self.currentTool = ToolTypeHighlighter;
    if (self.inputMode == InputModeMacControl) self.inputMode = InputModeAuto;
    [self updateUIState];
}

- (void)selectPen {
    self.currentTool = ToolTypePen;
    if (self.inputMode == InputModeMacControl) self.inputMode = InputModeAuto;
    [self updateUIState];
}

- (void)selectEraser {
    self.currentTool = ToolTypeEraser;
    if (self.inputMode == InputModeMacControl) self.inputMode = InputModeAuto;
    [self updateUIState];
}

- (void)selectColor:(NSButton *)sender {
    if (sender.tag >= 0 && sender.tag < (NSInteger)self.palette.count) {
        self.currentColor = self.palette[sender.tag];
        if (self.currentTool == ToolTypeEraser) {
            self.currentTool = ToolTypeHighlighter;
        }
        if (self.inputMode == InputModeMacControl) self.inputMode = InputModeAuto;
        [self updateUIState];
    }
}

- (void)undoStroke {
    for (OverlayWindow *w in self.overlayWindows) {
        [w.canvasView undo];
    }
}

- (void)clearAll {
    for (OverlayWindow *w in self.overlayWindows) {
        [w.canvasView clearAll];
    }
}

- (void)copyScreenshot {
    NSTask *task = [[NSTask alloc] init];
    task.launchPath = @"/usr/sbin/screencapture";
    task.arguments = @[@"-c"];
    @try {
        [task launch];
    } @catch (NSException *e) {}
}

- (void)quitApp {
    [NSApplication.sharedApplication terminate:nil];
}

- (void)updateOverlayMouseAcceptance {
    BOOL acceptDrawing = NO;
    if (self.inputMode == InputModeDraw) {
        acceptDrawing = YES;
    } else if (self.inputMode == InputModeAuto) {
        acceptDrawing = self.pencilActiveInAuto;
    }

    for (OverlayWindow *w in self.overlayWindows) {
        w.ignoresMouseEvents = !acceptDrawing;
    }
}

- (void)updateUIState {
    [self updateOverlayMouseAcceptance];

    for (OverlayWindow *w in self.overlayWindows) {
        w.canvasView.activeTool = self.currentTool;
        w.canvasView.activeColor = self.currentColor;
    }

    if (self.inputMode == InputModeAuto) {
        self.modeButton.title = @"Auto: Pencil";
        if (@available(macOS 10.14, *)) {
            self.modeButton.contentTintColor = [NSColor systemTealColor];
        }
        if (@available(macOS 11.0, *)) {
            self.statusItem.button.image = [NSImage imageWithSystemSymbolName:@"pencil.tip.crop.circle.fill" accessibilityDescription:@"Auto Pencil Mode"];
        }
    } else if (self.inputMode == InputModeDraw) {
        self.modeButton.title = @"Draw: ON";
        if (@available(macOS 10.14, *)) {
            self.modeButton.contentTintColor = [NSColor systemGreenColor];
        }
        if (@available(macOS 11.0, *)) {
            self.statusItem.button.image = [NSImage imageWithSystemSymbolName:@"pencil.tip.crop.circle.fill" accessibilityDescription:@"Drawing Active"];
        }
    } else {
        self.modeButton.title = @"Mac Control";
        if (@available(macOS 10.14, *)) {
            self.modeButton.contentTintColor = [NSColor systemOrangeColor];
        }
        if (@available(macOS 11.0, *)) {
            self.statusItem.button.image = [NSImage imageWithSystemSymbolName:@"pencil.tip.crop.circle" accessibilityDescription:@"Click-Through"];
        }
    }

    self.highlighterBtn.state = (self.currentTool == ToolTypeHighlighter) ? NSControlStateValueOn : NSControlStateValueOff;
    self.penBtn.state = (self.currentTool == ToolTypePen) ? NSControlStateValueOn : NSControlStateValueOff;
    self.eraserBtn.state = (self.currentTool == ToolTypeEraser) ? NSControlStateValueOn : NSControlStateValueOff;

    for (NSUInteger i = 0; i < self.colorButtons.count; i++) {
        BOOL isSelected = ([self.palette[i] isEqual:self.currentColor] && self.currentTool != ToolTypeEraser);
        self.colorButtons[i].layer.borderColor = isSelected ? [NSColor whiteColor].CGColor : [NSColor clearColor].CGColor;
    }
}

- (void)registerHotKeys {
    EventTypeSpec eventType;
    eventType.eventClass = kEventClassKeyboard;
    eventType.eventKind = kEventHotKeyPressed;
    InstallApplicationEventHandler(&HotKeyHandler, 1, &eventType, (__bridge void *)self, NULL);

    EventHotKeyRef hk1, hk2, hk3;
    EventHotKeyID id1 = { 'POVL', 1 };
    RegisterEventHotKey(kVK_ANSI_A, cmdKey | shiftKey, id1, GetApplicationEventTarget(), 0, &hk1);

    EventHotKeyID id2 = { 'POVL', 2 };
    RegisterEventHotKey(kVK_ANSI_X, cmdKey | shiftKey, id2, GetApplicationEventTarget(), 0, &hk2);

    EventHotKeyID id3 = { 'POVL', 3 };
    RegisterEventHotKey(kVK_ANSI_Q, cmdKey | shiftKey, id3, GetApplicationEventTarget(), 0, &hk3);
}

@end

int main(int argc, const char * argv[]) {
    (void)argc;
    (void)argv;
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        AppDelegate *delegate = [[AppDelegate alloc] init];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
