#import <Foundation/Foundation.h>

extern void pl_hot_reload_start(void);

__attribute__((constructor)) static void pl_hot_reload_boot(void) { pl_hot_reload_start(); }
