#!/usr/bin/env python3
"""Writes Barbell.xcodeproj. The source folders are synchronized with Xcode, so files are never listed
here; run this again only to change targets or build settings."""
import hashlib, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
ID = "com.mohammedsunainali.barbell"   # a separate app from the Capacitor one, so that app's data moves over by backup; see docs/release
def u(name): return hashlib.md5(name.encode()).hexdigest()[:24].upper()
def q(v): return '"' + str(v).replace('\\', '\\\\').replace('"', '\\"') + '"'
objs = []
def obj(name, isa, /, **kw):
    def val(v):
        if isinstance(v, dict): return "{ " + " ".join(f"{q(k)} = {val(x)};" for k, x in v.items()) + " }"
        if isinstance(v, (list, tuple)): return "( " + " ".join(val(x) + "," for x in v) + " )"
        return q(v)
    objs.append(f"\t\t{u(name)} /* {name} */ = {{ isa = {isa}; " + " ".join(f"{k} = {val(v)};" for k, v in kw.items()) + " };")
    return u(name)

base = dict(
    ALWAYS_SEARCH_USER_PATHS="NO", CLANG_ENABLE_MODULES="YES", ENABLE_USER_SCRIPT_SANDBOXING="YES", ENABLE_STRICT_OBJC_MSGSEND="YES",
    IPHONEOS_DEPLOYMENT_TARGET="18.0", SDKROOT="iphoneos", TARGETED_DEVICE_FAMILY="1", SWIFT_VERSION="6.0",
    SWIFT_APPROACHABLE_CONCURRENCY="YES", SWIFT_EMIT_LOC_STRINGS="YES", MARKETING_VERSION="1.0", CURRENT_PROJECT_VERSION="3",
    CODE_SIGN_STYLE="Automatic", GENERATE_INFOPLIST_FILE="YES", GCC_WARN_UNUSED_VARIABLE="YES", CLANG_WARN_SUSPICIOUS_MOVES="YES",
    ENABLE_ENHANCED_SECURITY="YES")
debug = dict(base, ONLY_ACTIVE_ARCH="YES", ENABLE_TESTABILITY="YES", SWIFT_OPTIMIZATION_LEVEL="-Onone", SWIFT_ACTIVE_COMPILATION_CONDITIONS="DEBUG", DEBUG_INFORMATION_FORMAT="dwarf", GCC_OPTIMIZATION_LEVEL="0")
release = dict(base, SWIFT_COMPILATION_MODE="wholemodule", DEBUG_INFORMATION_FORMAT="dwarf-with-dsym", VALIDATE_PRODUCT="YES")
run = ["$(inherited)", "@executable_path/Frameworks"]
targets = {
    "Barbell": ("com.apple.product-type.application", "Barbell.app", "wrapper.application", ["Barbell", "Shared"], dict(
        PRODUCT_BUNDLE_IDENTIFIER=ID, PRODUCT_NAME="Barbell", INFOPLIST_FILE="Config/App-Info.plist", SWIFT_DEFAULT_ACTOR_ISOLATION="MainActor",
        ASSETCATALOG_COMPILER_APPICON_NAME="AppIcon", ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME="AccentColor", LD_RUNPATH_SEARCH_PATHS=run, ENABLE_PREVIEWS="YES",
        INFOPLIST_KEY_CFBundleDisplayName="BARBELL", INFOPLIST_KEY_LSApplicationCategoryType="public.app-category.healthcare-fitness", INFOPLIST_KEY_UIUserInterfaceStyle="Dark",
        INFOPLIST_KEY_UIStatusBarStyle="UIStatusBarStyleLightContent",
        INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone="UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight")),
    "BarbellWidgets": ("com.apple.product-type.app-extension", "BarbellWidgets.appex", "wrapper.app-extension", ["BarbellWidgets", "Shared"], dict(
        PRODUCT_BUNDLE_IDENTIFIER=ID + ".widgets", PRODUCT_NAME="BarbellWidgets", INFOPLIST_FILE="Config/Widgets-Info.plist", INFOPLIST_KEY_CFBundleDisplayName="BARBELL",
        LD_RUNPATH_SEARCH_PATHS=run + ["@executable_path/../../Frameworks"], SKIP_INSTALL="YES", APPLICATION_EXTENSION_API_ONLY="YES", ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME="AccentColor")),
    "BarbellTests": ("com.apple.product-type.bundle.unit-test", "BarbellTests.xctest", "wrapper.cfbundle", ["BarbellTests"], dict(
        PRODUCT_BUNDLE_IDENTIFIER=ID + ".tests", PRODUCT_NAME="BarbellTests", SWIFT_DEFAULT_ACTOR_ISOLATION="MainActor", TEST_HOST="$(BUILT_PRODUCTS_DIR)/Barbell.app/Barbell", BUNDLE_LOADER="$(TEST_HOST)")),
    "BarbellUITests": ("com.apple.product-type.bundle.ui-testing", "BarbellUITests.xctest", "wrapper.cfbundle", ["BarbellUITests"], dict(
        PRODUCT_BUNDLE_IDENTIFIER=ID + ".uitests", PRODUCT_NAME="BarbellUITests", TEST_TARGET_NAME="Barbell")),
}
folders = ["Barbell", "Shared", "BarbellWidgets", "BarbellTests", "BarbellUITests"]
for f in folders: obj("folder " + f, "PBXFileSystemSynchronizedRootGroup", path=f, sourceTree="<group>")
def configs(name, d, r):
    a = obj(name + " Debug", "XCBuildConfiguration", name="Debug", buildSettings=d); b = obj(name + " Release", "XCBuildConfiguration", name="Release", buildSettings=r)
    return obj(name + " configurations", "XCConfigurationList", buildConfigurations=[a, b], defaultConfigurationIsVisible="0", defaultConfigurationName="Release")
pkg = obj("package BarbellCore", "XCLocalSwiftPackageReference", relativePath="BarbellCore")
def dep(target, on):
    proxy = obj(f"proxy {target} {on}", "PBXContainerItemProxy", containerPortal=u("project"), proxyType="1", remoteGlobalIDString=u("target " + on), remoteInfo=on)
    return obj(f"dependency {target} {on}", "PBXTargetDependency", target=u("target " + on), targetProxy=proxy)
for name, (ptype, product, ftype, groups, settings) in targets.items():
    obj("product " + name, "PBXFileReference", explicitFileType=ftype, includeInIndex="0", path=product, sourceTree="BUILT_PRODUCTS_DIR")
    files, products = [], []
    if name in ("Barbell", "BarbellTests"):
        p = obj("core in " + name, "XCSwiftPackageProductDependency", productName="BarbellCore", package=pkg); products = [p]
        files = [obj("link core in " + name, "PBXBuildFile", productRef=p)] if name == "Barbell" else []
        if name == "BarbellTests": products = []
    phases = [obj(f"{name} {k}", "PBX" + k + "BuildPhase", buildActionMask="2147483647", files=files if k == "Frameworks" else [], runOnlyForDeploymentPostprocessing="0") for k in ("Sources", "Frameworks", "Resources")]
    deps = []
    if name == "Barbell":
        embed = obj("embed widgets", "PBXBuildFile", fileRef=u("product BarbellWidgets"), settings=dict(ATTRIBUTES=["RemoveHeadersOnCopy"]))
        phases.append(obj("Barbell embed", "PBXCopyFilesBuildPhase", name="Embed Extensions", buildActionMask="2147483647", dstPath="", dstSubfolderSpec="13", files=[embed], runOnlyForDeploymentPostprocessing="0"))
        deps = [dep(name, "BarbellWidgets")]
    elif name != "BarbellWidgets": deps = [dep(name, "Barbell")]
    obj("target " + name, "PBXNativeTarget", name=name, productName=name, productType=ptype, productReference=u("product " + name), buildPhases=phases, buildRules=[], dependencies=deps,
        fileSystemSynchronizedGroups=[u("folder " + g) for g in groups], packageProductDependencies=products, buildConfigurationList=configs(name, settings, settings))
obj("products", "PBXGroup", name="Products", sourceTree="<group>", children=[u("product " + n) for n in targets])
obj("root", "PBXGroup", sourceTree="<group>", children=[u("folder " + f) for f in folders] + [u("products")])
obj("project", "PBXProject", attributes=dict(BuildIndependentTargetsInParallel="1", LastUpgradeCheck="2730", LastSwiftUpdateCheck="2730", TargetAttributes={u("target BarbellTests"): dict(TestTargetID=u("target Barbell")), u("target BarbellUITests"): dict(TestTargetID=u("target Barbell"))}),
    buildConfigurationList=configs("project", debug, release), developmentRegion="en", hasScannedForEncodings="0", knownRegions=["en", "Base"], mainGroup=u("root"), minimizedProjectReferenceProxies="1", packageReferences=[pkg], preferredProjectObjectVersion="77",
    productRefGroup=u("products"), projectDirPath="", projectRoot="", targets=[u("target " + n) for n in targets])
(root / "Barbell.xcodeproj/project.pbxproj").write_text("// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {};\n\tobjectVersion = 77;\n\tobjects = {\n" + "\n".join(objs) + "\n\t};\n\trootObject = " + u("project") + ";\n}\n")

def ref(n): return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{u("target " + n)}" BuildableName="{targets[n][1]}" BlueprintName="{n}" ReferencedContainer="container:Barbell.xcodeproj"/>'
tests = "".join(f'<TestableReference skipped="NO" parallelizable="NO">{ref(n)}</TestableReference>' for n in ("BarbellTests", "BarbellUITests"))
(root / "Barbell.xcodeproj/xcshareddata/xcschemes/Barbell.xcscheme").write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2730" version="1.7">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{ref("Barbell")}</BuildActionEntry></BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables>{tests}</Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{ref("Barbell")}</BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{ref("Barbell")}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
''')

# Enhanced Security builds the app for arm64e too. Packages only follow when the workspace says so; without this no archive can be made.
settings = root / "Barbell.xcodeproj/project.xcworkspace/xcshareddata/WorkspaceSettings.xcsettings"
settings.parent.mkdir(parents=True, exist_ok=True)
settings.write_text('''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>iOSPackagesShouldBuildARM64e</key><true/></dict></plist>
''')
