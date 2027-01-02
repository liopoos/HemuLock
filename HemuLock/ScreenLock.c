//
//  ScreenLock.c
//  HemuLock
//
//  Created by hades on 2021/4/1.
//

#include "ScreenLock.h"
#include <dlfcn.h>

// Resolve the private login framework only on demand so its absence cannot prevent launch.
int lockScreenNow(void)
{
    void *login = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_LAZY | RTLD_LOCAL);
    if (!login) return -1;
    int (*lockScreen)(void) = dlsym(login, "SACLockScreenImmediate");
    int result = lockScreen ? lockScreen() : -2;
    dlclose(login);
    return result;
}
