#import <Foundation/Foundation.h>
#import <Capacitor/Capacitor.h>

// Bridges the Swift ShellPlugin into Capacitor's Objective-C plugin registry.
CAP_PLUGIN(ShellPlugin, "Shell",
           CAP_PLUGIN_METHOD(setAppearance, CAPPluginReturnPromise);
           CAP_PLUGIN_METHOD(ready, CAPPluginReturnPromise);
           CAP_PLUGIN_METHOD(haptic, CAPPluginReturnPromise);
)
