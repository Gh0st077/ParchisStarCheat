// Parchis Star Cheat - 100% runtime (sin offsets) - by Gh0st77
// Hooks: il2cpp (UnityEngine.Random.Range, System.Random.Next*, metodos dados)
//        + fallback ObjC (selectores roll/dice/random/dado) + RNG nativo C.
// Funciona online: altera el resultado antes de que el juego lo envie.

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
#import <string.h>
#import <strings.h>
#import <stdlib.h>
#import <math.h>
#include "substrate.h"

// ============================================================
//  Estado global
// ============================================================
static BOOL gForceSix    = NO;   // switch maestro
static BOOL gForceMax    = YES;  // Random.Range/Next(max) devuelven el maximo
static int  gHooksIl2cpp = 0;
static int  gHooksObjC   = 0;
static int  gHooksNative = 0;

// ============================================================
//  Tipos y API il2cpp (resueltos con dlsym)
// ============================================================
typedef struct Il2CppDomain Il2CppDomain;
typedef struct Il2CppClass  Il2CppClass;
typedef struct MethodInfo   MethodInfo;
typedef struct Il2CppType   Il2CppType;
typedef struct Il2CppImage  { const char *name; } Il2CppImage;
typedef struct Il2CppAssembly { Il2CppImage *image; } Il2CppAssembly;

static Il2CppDomain *(*p_domain_get)(void);
static const Il2CppAssembly **(*p_domain_get_assemblies)(const Il2CppDomain *, size_t *);
static Il2CppClass *(*p_class_from_name)(Il2CppImage *, const char *, const char *);
static const MethodInfo *(*p_class_get_methods)(Il2CppClass *, void **);
static const char *(*p_method_get_name)(const MethodInfo *);
static char *(*p_type_get_name)(const Il2CppType *);
static const Il2CppType *(*p_method_get_return_type)(const MethodInfo *);
static uint32_t (*p_method_get_param_count)(const MethodInfo *);

static void *methodPtr(const MethodInfo *m) {
    // En il2cpp modernos el primer campo de MethodInfo es methodPointer.
    return m ? *(void * const *)m : NULL;
}

static BOOL nameHas(const char *s, const char *sub) {
    return (s && sub) ? (strcasestr(s, sub) != NULL) : NO;
}

// ============================================================
//  Hooks il2cpp: Random
// ============================================================
static int32_t (*orig_RangeII)(int32_t, int32_t);
static int32_t hook_RangeII(int32_t min, int32_t max) {
    int32_t r = orig_RangeII ? orig_RangeII(min, max) : min;
    if (gForceSix && gForceMax && max > min) return max - 1;
    return r;
}

static int32_t (*orig_Next0)(void *);
static int32_t hook_Next0(void *self) {
    int32_t r = orig_Next0 ? orig_Next0(self) : 0;
    if (gForceSix) return 6;
    return r;
}

static int32_t (*orig_Next1)(void *, int32_t);
static int32_t hook_Next1(void *self, int32_t maxValue) {
    int32_t r = orig_Next1 ? orig_Next1(self, maxValue) : 0;
    if (gForceSix && gForceMax && maxValue > 0) return (maxValue > 6) ? 6 : maxValue - 1;
    return r;
}

static int32_t (*orig_Next2)(void *, int32_t, int32_t);
static int32_t hook_Next2(void *self, int32_t min, int32_t max) {
    int32_t r = orig_Next2 ? orig_Next2(self, min, max) : min;
    if (gForceSix && gForceMax && max > min) return max - 1;
    return r;
}

// Metodos genericos de dados (devuelven Int32 y no reciben args)
static const int kMaxGeneric = 32;
static void *gGenericOrig[kMaxGeneric];
static int   gGenericCount = 0;

static int32_t genericHook(void) {
    return gForceSix ? 6 : 1;
}

static void hookDiceMethod(const MethodInfo *mi) {
    void *ptr = methodPtr(mi);
    if (!ptr || gGenericCount >= kMaxGeneric) return;
    MSHookFunction(ptr, (void *)genericHook, &gGenericOrig[gGenericCount]);
    gGenericCount++;
    gHooksIl2cpp++;
}

static void hookClassByName(Il2CppImage *img, const char *ns, const char *cls,
                            const char *methodName, void *repl, void **orig) {
    Il2CppClass *k = p_class_from_name(img, ns, cls);
    if (!k) return;
    void *iter = NULL;
    const MethodInfo *m;
    while ((m = p_class_get_methods(k, &iter))) {
        const char *mn = p_method_get_name(m);
        if (!mn || strcmp(mn, methodName) != 0) continue;
        void *ptr = methodPtr(m);
        if (!ptr || (orig && *orig)) continue;
        MSHookFunction(ptr, repl, orig);
        gHooksIl2cpp++;
        return;
    }
}

static void hookGenericDice(Il2CppImage *img) {
    static const char *classes[] = {
        "Dice", "DiceManager", "DiceController", "DiceRoller", "DiceBehaviour",
        "DiceBehaviourController", "GameDice", "BoardDice", "RandomDice",
        "GameManager", "BoardManager", "TurnManager", "GameController", NULL
    };
    static const char *nss[] = { "", "Parchis", "ParchisStar", "Game", "Core", "Gameplay", NULL };
    for (int i = 0; classes[i] && gGenericCount < kMaxGeneric; i++) {
        for (int j = 0; nss[j] && gGenericCount < kMaxGeneric; j++) {
            Il2CppClass *k = p_class_from_name(img, nss[j], classes[i]);
            if (!k) continue;
            void *iter = NULL;
            const MethodInfo *m;
            while ((m = p_class_get_methods(k, &iter)) && gGenericCount < kMaxGeneric) {
                const char *mn = p_method_get_name(m);
                if (!mn) continue;
                BOOL dice = nameHas(mn, "roll") || nameHas(mn, "dice") ||
                            nameHas(mn, "dado") || nameHas(mn, "throwDice");
                if (!dice || p_method_get_param_count(m) != 0) continue;
                const Il2CppType *rt = p_method_get_return_type(m);
                if (rt && p_type_get_name) {
                    char *tn = p_type_get_name(rt);
                    BOOL ok = tn && strcmp(tn, "System.Int32") == 0;
                    if (!ok) continue;
                }
                hookDiceMethod(m);
            }
            break;
        }
    }
}

static void setupIl2cpp(void) {
    void *h = dlopen(NULL, RTLD_NOW);
    if (!h) return;
    p_domain_get             = (__typeof__(p_domain_get))dlsym(h, "il2cpp_domain_get");
    p_domain_get_assemblies  = (__typeof__(p_domain_get_assemblies))dlsym(h, "il2cpp_domain_get_assemblies");
    p_class_from_name        = (__typeof__(p_class_from_name))dlsym(h, "il2cpp_class_from_name");
    p_class_get_methods      = (__typeof__(p_class_get_methods))dlsym(h, "il2cpp_class_get_methods");
    p_method_get_name        = (__typeof__(p_method_get_name))dlsym(h, "il2cpp_method_get_name");
    p_type_get_name          = (__typeof__(p_type_get_name))dlsym(h, "il2cpp_type_get_name");
    p_method_get_return_type = (__typeof__(p_method_get_return_type))dlsym(h, "il2cpp_method_get_return_type");
    p_method_get_param_count = (__typeof__(p_method_get_param_count))dlsym(h, "il2cpp_method_get_param_count");
    if (!p_domain_get || !p_domain_get_assemblies || !p_class_from_name ||
        !p_class_get_methods || !p_method_get_name) return;

    Il2CppDomain *dom = p_domain_get();
    size_t n = 0;
    const Il2CppAssembly **asms = p_domain_get_assemblies(dom, &n);
    if (!asms) return;

    for (size_t i = 0; i < n; i++) {
        Il2CppImage *img = asms[i]->image;
        if (!img) continue;
        hookClassByName(img, "UnityEngine", "Random", "Range",
                        (void *)hook_RangeII, (void **)&orig_RangeII);
        hookGenericDice(img);
    }
    // Overloads de System.Random.Next (el nombre se repite)
    for (size_t i = 0; i < n; i++) {
        Il2CppImage *img = asms[i]->image;
        if (!img) continue;
        Il2CppClass *k = p_class_from_name(img, "System", "Random");
        if (!k) continue;
        void *iter = NULL;
        const MethodInfo *m;
        while ((m = p_class_get_methods(k, &iter))) {
            const char *mn = p_method_get_name(m);
            if (!mn || strcmp(mn, "Next") != 0) continue;
            void *ptr = methodPtr(m);
            if (!ptr) continue;
            uint32_t pc = p_method_get_param_count(m);
            const Il2CppType *rt = p_method_get_return_type(m);
            char *tn = (rt && p_type_get_name) ? p_type_get_name(rt) : NULL;
            BOOL isInt = tn && strcmp(tn, "System.Int32") == 0;
            if (!isInt) continue;
            if (pc == 0 && !orig_Next0) {
                MSHookFunction(ptr, (void *)hook_Next0, (void **)&orig_Next0);
                gHooksIl2cpp++;
            } else if (pc == 1 && !orig_Next1) {
                MSHookFunction(ptr, (void *)hook_Next1, (void **)&orig_Next1);
                gHooksIl2cpp++;
            } else if (pc == 2 && !orig_Next2) {
                MSHookFunction(ptr, (void *)hook_Next2, (void **)&orig_Next2);
                gHooksIl2cpp++;
            }
        }
    }
}

// ============================================================
//  Fallback ObjC: selectores 0-args que devuelven entero
// ============================================================
static NSMutableDictionary *gOrigImps;

static NSInteger objcHook(id self, SEL _cmd) {
    NSString *key = [NSString stringWithFormat:@"%s::%s",
                     class_getName(object_getClass(self)), sel_getName(_cmd)];
    IMP orig = (IMP)[gOrigImps[key] pointerValue];
    if (!orig) return 0;
    NSMethodSignature *sig = [self methodSignatureForSelector:_cmd];
    const char *rt = sig.methodReturnType;
    BOOL isInt = rt && (rt[0]=='q'||rt[0]=='i'||rt[0]=='l'||rt[0]=='s'||rt[0]=='c');
    NSInteger r = ((NSInteger (*)(id, SEL))orig)(self, _cmd);
    if (gForceSix && isInt && r >= 1 && r <= 6) return 6;
    return r;
}

static void setupObjC(void) {
    gOrigImps = [NSMutableDictionary dictionary];
    int count = objc_getClassList(NULL, 0);
    if (count <= 0) return;
    Class *classes = (Class *)malloc(sizeof(Class) * count);
    count = objc_getClassList(classes, count);
    for (int i = 0; i < count; i++) {
        Class cls = classes[i];
        const char *cn = class_getName(cls);
        if (!cn || !strncmp(cn, "NS", 2) || !strncmp(cn, "UI", 2)) continue;
        unsigned int mc = 0;
        Method *ms = class_copyMethodList(cls, &mc);
        for (unsigned int j = 0; j < mc; j++) {
            SEL sel = method_getName(ms[j]);
            const char *sn = sel_getName(sel);
            if (!nameHas(sn, "roll") && !nameHas(sn, "dice") &&
                !nameHas(sn, "random") && !nameHas(sn, "dado")) continue;
            if (method_getNumberOfArguments(ms[j]) != 2) continue;
            char *rt = method_copyReturnType(ms[j]);
            BOOL isInt = rt && (rt[0]=='q'||rt[0]=='i'||rt[0]=='l'||rt[0]=='s'||rt[0]=='c');
            free(rt);
            if (!isInt) continue;
            IMP orig = method_setImplementation(ms[j], (IMP)objcHook);
            if (orig) {
                gOrigImps[[NSString stringWithFormat:@"%s::%s", cn, sn]] =
                    [NSValue valueWithPointer:orig];
                gHooksObjC++;
            }
        }
        free(ms);
    }
    free(classes);
}

// ============================================================
//  Fallback RNG nativo C
// ============================================================
static int (*orig_rand)(void);
static int hook_rand(void) {
    int r = orig_rand ? orig_rand() : 0;
    if (gForceSix) return 6;
    return r;
}

static uint32_t (*orig_arc4random_uniform)(uint32_t);
static uint32_t hook_arc4random_uniform(uint32_t bound) {
    uint32_t r = orig_arc4random_uniform ? orig_arc4random_uniform(bound) : 0;
    if (gForceSix && bound > 0) return (bound > 6) ? 5 : bound - 1;
    return r;
}

static void setupNative(void) {
    void *h = dlopen(NULL, RTLD_NOW);
    if (!h) return;
    void *p = dlsym(h, "rand");
    if (p) { MSHookFunction(p, (void *)hook_rand, (void **)&orig_rand); gHooksNative++; }
    p = dlsym(h, "arc4random_uniform");
    if (p) { MSHookFunction(p, (void *)hook_arc4random_uniform, (void **)&orig_arc4random_uniform); gHooksNative++; }
}

// ============================================================
//  Menu flotante
// ============================================================
@interface CheatPanel : UIWindow
@property (nonatomic, strong) UILabel *btnSix;
@property (nonatomic, strong) UIButton *btnReset;
@property (nonatomic, strong) UILabel *info;
@property (nonatomic, strong) UIView *box;
@property (nonatomic, assign) BOOL minimized;
@end

@implementation CheatPanel

- (void)refresh {
    self.btnSix.text = gForceSix ? @"SIEMPRE 6: ON" : @"SIEMPRE 6: OFF";
    self.btnSix.backgroundColor = gForceSix
        ? [UIColor colorWithRed:0.10 green:0.70 blue:0.30 alpha:0.95]
        : [UIColor colorWithRed:0.25 green:0.25 blue:0.25 alpha:0.90];
    self.info.text = [NSString stringWithFormat:@"il2cpp:%d objc:%d nat:%d",
                      gHooksIl2cpp, gHooksObjC, gHooksNative];
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.windowLevel   = UIWindowLevelAlert + 10;
    self.backgroundColor = [UIColor clearColor];
    self.rootViewController = [UIViewController new];

    self.box = [[UIView alloc] initWithFrame:self.bounds];
    self.box.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.88];
    self.box.layer.cornerRadius = 14;
    self.box.layer.borderWidth = 1;
    self.box.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.25].CGColor;
    self.box.clipsToBounds = YES;
    self.rootViewController.view.backgroundColor = [UIColor clearColor];
    [self.rootViewController.view addSubview:self.box];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 190, 30)];
    title.text = @"Parchis Star - Gh0st77";
    title.font = [UIFont boldSystemFontOfSize:12];
    title.textColor = [UIColor whiteColor];
    title.textAlignment = NSTextAlignmentCenter;
    title.backgroundColor = [UIColor colorWithWhite:0.18 alpha:0.9];
    title.userInteractionEnabled = YES;
    [self.box addSubview:title];
    [title addGestureRecognizer:[[UIPanGestureRecognizer alloc]
        initWithTarget:self action:@selector(pan:)]];

    UIButton *min = [UIButton buttonWithType:UIButtonTypeSystem];
    min.frame = CGRectMake(160, 1, 28, 28);
    [min setTitle:@"-" forState:UIControlStateNormal];
    [min setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [min addTarget:self action:@selector(toggleMin) forControlEvents:UIControlEventTouchUpInside];
    [self.box addSubview:min];

    self.btnSix = [[UILabel alloc] initWithFrame:CGRectMake(8, 34, 174, 36)];
    self.btnSix.textAlignment = NSTextAlignmentCenter;
    self.btnSix.font = [UIFont boldSystemFontOfSize:14];
    self.btnSix.textColor = [UIColor whiteColor];
    self.btnSix.layer.cornerRadius = 8;
    self.btnSix.clipsToBounds = YES;
    self.btnSix.userInteractionEnabled = YES;
    [self.box addSubview:self.btnSix];
    [self.btnSix addGestureRecognizer:[[UITapGestureRecognizer alloc]
        initWithTarget:self action:@selector(toggleSix)]];

    self.btnReset = [UIButton buttonWithType:UIButtonTypeSystem];
    self.btnReset.frame = CGRectMake(8, 74, 174, 32);
    [self.btnReset setTitle:@"RESET (todo normal)" forState:UIControlStateNormal];
    [self.btnReset setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.btnReset.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    self.btnReset.backgroundColor = [UIColor colorWithRed:0.80 green:0.15 blue:0.15 alpha:0.95];
    self.btnReset.layer.cornerRadius = 8;
    [self.btnReset addTarget:self action:@selector(resetAll) forControlEvents:UIControlEventTouchUpInside];
    [self.box addSubview:self.btnReset];

    self.info = [[UILabel alloc] initWithFrame:CGRectMake(8, 108, 174, 16)];
    self.info.font = [UIFont systemFontOfSize:9];
    self.info.textColor = [UIColor lightGrayColor];
    self.info.textAlignment = NSTextAlignmentCenter;
    [self.box addSubview:self.info];

    self.frame = CGRectMake(10, 80, 190, 128);
    self.box.frame = self.bounds;

    [self refresh];
    self.hidden = NO;
    return self;
}

- (void)toggleSix { gForceSix = !gForceSix; [self refresh]; }

- (void)resetAll {
    gForceSix = NO;
    [self refresh];
}

- (void)toggleMin {
    self.minimized = !self.minimized;
    CGFloat h = self.minimized ? 30 : 128;
    CGRect f = self.frame; f.size.height = h; self.frame = f;
    self.box.frame = self.bounds;
}

- (void)pan:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self.superview];
    CGRect f = self.frame; f.origin.x += t.x; f.origin.y += t.y;
    self.frame = f;
    [g setTranslation:CGPointZero inView:self.superview];
}
@end

// ============================================================
//  Bootstrap
// ============================================================
static void startCheat(void) {
    setupIl2cpp();
    setupObjC();
    setupNative();
    CheatPanel *panel = [[CheatPanel alloc] initWithFrame:CGRectMake(10, 80, 190, 128)];
    if (@available(iOS 13.0, *)) {
        for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
            if ([sc isKindOfClass:[UIWindowScene class]]) { panel.windowScene = (UIWindowScene *)sc; break; }
        }
    }
    panel.hidden = NO;
}

__attribute__((constructor))
static void cheatInit(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ startCheat(); });
}
