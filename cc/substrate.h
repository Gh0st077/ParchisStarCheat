// Minimal substrate declarations (los símbolos se resuelven en runtime)
#ifndef MINI_SUBSTRATE_H
#define MINI_SUBSTRATE_H
#ifdef __cplusplus
extern "C" {
#endif
typedef void MSHookFunction(void *symbol, void *hook, void **old);
#ifdef __cplusplus
}
#endif
#endif
