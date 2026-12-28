'use strict';
// 生成 AnimeRepublic.xcodeproj/project.pbxproj（纯 Node，无依赖）
const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '..');
const srcDir = path.join(root, 'AnimeRepublic');
const projDir = path.join(root, 'AnimeRepublic.xcodeproj');

const swiftFiles = fs.readdirSync(srcDir).filter(f => f.endsWith('.swift')).sort();
const resDir = path.join(srcDir, 'Resources');
const resFiles = fs.existsSync(resDir) ? fs.readdirSync(resDir).filter(f => !f.startsWith('.')).sort() : [];
let counter = 0;
const nid = () => (++counter).toString(16).toUpperCase().padStart(24, '0');

const ids = {};
swiftFiles.forEach(f => { ids[f] = { ref: nid(), build: nid() }; });
const resIds = {};
resFiles.forEach(f => { resIds[f] = { ref: nid(), build: nid() }; });

const assetRef = nid(), assetBuild = nid(), plistRef = nid(), productRef = nid();
const vlcRef = nid(), vlcLink = nid(), vlcEmbed = nid();
const kfPkgRef = nid(), kfProduct = nid(), kfBuild = nid();
const ksPkgRef = nid(), ksProduct = nid(), ksBuild = nid();
const ffPkgRef = nid(), ffProduct = nid(), ffBuild = nid();
const grpRoot = nid(), grpSrc = nid(), grpProducts = nid();
const targetId = nid(), projectId = nid();
const phSources = nid(), phFrameworks = nid(), phResources = nid(), phEmbed = nid();
const cfgListProj = nid(), cfgListTarget = nid();
const cfgProjDebug = nid(), cfgProjRelease = nid(), cfgTgtDebug = nid(), cfgTgtRelease = nid();

const buildFiles = swiftFiles
  .map(f => `\t\t${ids[f].build} /* ${f} in Sources */ = {isa = PBXBuildFile; fileRef = ${ids[f].ref} /* ${f} */; };`)
  .concat([
    `\t\t${assetBuild} /* Assets.xcassets in Resources */ = {isa = PBXBuildFile; fileRef = ${assetRef} /* Assets.xcassets */; };`,
    `\t\t${vlcLink} /* MobileVLCKit.xcframework in Frameworks */ = {isa = PBXBuildFile; fileRef = ${vlcRef} /* MobileVLCKit.xcframework */; };`,
    `\t\t${kfBuild} /* Kingfisher in Frameworks */ = {isa = PBXBuildFile; productRef = ${kfProduct} /* Kingfisher */; };`,
    `\t\t${ksBuild} /* KSPlayer in Frameworks */ = {isa = PBXBuildFile; productRef = ${ksProduct} /* KSPlayer */; };`,
    `\t\t${ffBuild} /* FFmpegKit in Frameworks */ = {isa = PBXBuildFile; productRef = ${ffProduct} /* FFmpegKit */; };`,
    `\t\t${vlcEmbed} /* MobileVLCKit.xcframework in Embed Frameworks */ = {isa = PBXBuildFile; fileRef = ${vlcRef} /* MobileVLCKit.xcframework */; settings = {ATTRIBUTES = (CodeSignOnCopy, RemoveHeadersOnCopy, ); }; };`
  ])
  .join('\n');

const swiftRefs = swiftFiles
  .map(f => `\t\t${ids[f].ref} /* ${f} */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ${f}; sourceTree = "<group>"; };`)
  .join('\n');

const sourceSection = swiftFiles.map(f => `\t\t\t\t${ids[f].build} /* ${f} in Sources */,`).join('\n');

const srcChildren = swiftFiles
  .map(f => `\t\t\t\t${ids[f].ref} /* ${f} */,`)
  .concat([`\t\t\t\t${assetRef} /* Assets.xcassets */,`, `\t\t\t\t${plistRef} /* Info.plist */,`])
  .join('\n');

const resBuild = resFiles.map(f => '\t\t' + resIds[f].build + ' /* ' + f + ' in Resources */ = {isa = PBXBuildFile; fileRef = ' + resIds[f].ref + ' /* ' + f + ' */; };').join('\n');
const resRefs = resFiles.map(f => '\t\t' + resIds[f].ref + ' /* ' + f + ' */ = {isa = PBXFileReference; lastKnownFileType = file; path = Resources/' + f + '; sourceTree = "<group>"; };').join('\n');
const resChildren = resFiles.map(f => '\t\t\t\t' + resIds[f].ref + ' /* ' + f + ' */,').join('\n');
const resPhase = resFiles.map(f => '\t\t\t\t' + resIds[f].build + ' /* ' + f + ' in Resources */,').join('\n');
const pbx = `// !$*UTF8*$!
{
\tarchiveVersion = 1;
\tclasses = {
\t};
\tobjectVersion = 56;
\tobjects = {

/* Begin PBXBuildFile section */
${buildFiles}
${resBuild}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
\t\t${productRef} /* AnimeRepublic.app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = AnimeRepublic.app; sourceTree = BUILT_PRODUCTS_DIR; };
${swiftRefs}
${resRefs}
\t\t${assetRef} /* Assets.xcassets */ = {isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = "<group>"; };
\t\t${plistRef} /* Info.plist */ = {isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = "<group>"; };
\t\t${vlcRef} /* MobileVLCKit.xcframework */ = {isa = PBXFileReference; lastKnownFileType = wrapper.xcframework; name = MobileVLCKit.xcframework; path = Vendor/MobileVLCKit.xcframework; sourceTree = SOURCE_ROOT; };
/* End PBXFileReference section */

/* Begin PBXCopyFilesBuildPhase section */
\t\t${phEmbed} /* Embed Frameworks */ = {
\t\t\tisa = PBXCopyFilesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tdstPath = "";
\t\t\tdstSubfolderSpec = 10;
\t\t\tfiles = (
\t\t\t\t${vlcEmbed} /* MobileVLCKit.xcframework in Embed Frameworks */,
\t\t\t);
\t\t\tname = "Embed Frameworks";
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
/* End PBXCopyFilesBuildPhase section */

/* Begin PBXFrameworksBuildPhase section */
\t\t${phFrameworks} /* Frameworks */ = {
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t\t${vlcLink} /* MobileVLCKit.xcframework in Frameworks */,
\t\t\t\t${kfBuild} /* Kingfisher in Frameworks */,
\t\t\t\t${ksBuild} /* KSPlayer in Frameworks */,
\t\t\t\t${ffBuild} /* FFmpegKit in Frameworks */,
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
\t\t${grpRoot} = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t${grpSrc} /* AnimeRepublic */,
\t\t\t\t${vlcRef} /* MobileVLCKit.xcframework */,
\t\t\t\t${grpProducts} /* Products */,
\t\t\t);
\t\t\tsourceTree = "<group>";
\t\t};
\t\t${grpSrc} /* AnimeRepublic */ = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
${srcChildren}
${resChildren}
\t\t\t);
\t\t\tpath = AnimeRepublic;
\t\t\tsourceTree = "<group>";
\t\t};
\t\t${grpProducts} /* Products */ = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t${productRef} /* AnimeRepublic.app */,
\t\t\t);
\t\t\tname = Products;
\t\t\tsourceTree = "<group>";
\t\t};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
\t\t${targetId} /* AnimeRepublic */ = {
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = ${cfgListTarget} /* Build configuration list for PBXNativeTarget "AnimeRepublic" */;
\t\t\tbuildPhases = (
\t\t\t\t${phSources} /* Sources */,
\t\t\t\t${phFrameworks} /* Frameworks */,
\t\t\t\t${phEmbed} /* Embed Frameworks */,
\t\t\t\t${phResources} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tpackageProductDependencies = (
\t\t\t\t${kfProduct} /* Kingfisher */,
\t\t\t\t${ksProduct} /* KSPlayer */,
\t\t\t\t${ffProduct} /* FFmpegKit */,
\t\t\t);
\t\t\tname = AnimeRepublic;
\t\t\tproductName = AnimeRepublic;
\t\t\tproductReference = ${productRef} /* AnimeRepublic.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\t${projectId} /* Project object */ = {
\t\t\tisa = PBXProject;
\t\t\tattributes = {
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1500;
\t\t\t\tLastUpgradeCheck = 1500;
\t\t\t\tTargetAttributes = {
\t\t\t\t\t${targetId} = {
\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;
\t\t\t\t\t};
\t\t\t\t};
\t\t\t};
\t\t\tbuildConfigurationList = ${cfgListProj} /* Build configuration list for PBXProject "AnimeRepublic" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tBase,
\t\t\t\t"zh-Hans",
\t\t\t);
\t\t\tmainGroup = ${grpRoot};
\t\t\tproductRefGroup = ${grpProducts} /* Products */;
\t\t\tpackageReferences = (
\t\t\t\t${kfPkgRef} /* XCRemoteSwiftPackageReference "Kingfisher" */,
\t\t\t\t${ksPkgRef} /* XCRemoteSwiftPackageReference "KSPlayer" */,
\t\t\t\t${ffPkgRef} /* XCRemoteSwiftPackageReference "FFmpegKit" */,
\t\t\t);
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t${targetId} /* AnimeRepublic */,
\t\t\t);
\t\t};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
\t\t${phResources} /* Resources */ = {
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t\t${assetBuild} /* Assets.xcassets in Resources */,
${resPhase}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
\t\t${phSources} /* Sources */ = {
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
${sourceSection}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
\t\t${cfgProjDebug} /* Debug */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ANALYZER_NONNULL = YES;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tDEBUG_INFORMATION_FORMAT = dwarf;
\t\t\t\tENABLE_STRICT_OBJC_MSGSEND = YES;
\t\t\t\tENABLE_TESTABILITY = YES;
\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu17;
\t\t\t\tGCC_NO_COMMON_BLOCKS = YES;
\t\t\t\tGCC_OPTIMIZATION_LEVEL = 0;
\t\t\t\tGCC_PREPROCESSOR_DEFINITIONS = (
\t\t\t\t\t"DEBUG=1",
\t\t\t\t\t"$(inherited)",
\t\t\t\t);
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 26.0;
\t\t\t\tMTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
\t\t\t\tMTL_FAST_MATH = YES;
\t\t\t\tONLY_ACTIVE_ARCH = YES;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-Onone";
\t\t\t};
\t\t\tname = Debug;
\t\t};
\t\t${cfgProjRelease} /* Release */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ANALYZER_NONNULL = YES;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tDEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
\t\t\t\tENABLE_NS_ASSERTIONS = NO;
\t\t\t\tENABLE_STRICT_OBJC_MSGSEND = YES;
\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu17;
\t\t\t\tGCC_NO_COMMON_BLOCKS = YES;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 26.0;
\t\t\t\tMTL_ENABLE_DEBUG_INFO = NO;
\t\t\t\tMTL_FAST_MATH = YES;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-O";
\t\t\t\tVALIDATE_PRODUCT = NO;
\t\t\t};
\t\t\tname = Release;
\t\t};
\t\t${cfgTgtDebug} /* Debug */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 137;
\t\t\t\tENABLE_PREVIEWS = YES;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = AnimeRepublic/Info.plist;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 26.0;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tOTHER_LDFLAGS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"-lc++",
\t\t\t\t\t"-lz",
\t\t\t\t\t"-lbz2",
\t\t\t\t\t"-lxml2",
\t\t\t\t\t"-liconv",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.8.68;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.dsh.anime;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = "1";
\t\t\t\tVALIDATE_PRODUCT = NO;
\t\t\t};
\t\t\tname = Debug;
\t\t};
\t\t${cfgTgtRelease} /* Release */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 137;
\t\t\t\tENABLE_PREVIEWS = YES;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = AnimeRepublic/Info.plist;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 26.0;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tOTHER_LDFLAGS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"-lc++",
\t\t\t\t\t"-lz",
\t\t\t\t\t"-lbz2",
\t\t\t\t\t"-lxml2",
\t\t\t\t\t"-liconv",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.8.68;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.dsh.anime;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = "1";
\t\t\t\tVALIDATE_PRODUCT = NO;
\t\t\t};
\t\t\tname = Release;
\t\t};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
\t\t${cfgListProj} /* Build configuration list for PBXProject "AnimeRepublic" */ = {
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t${cfgProjDebug} /* Debug */,
\t\t\t\t${cfgProjRelease} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t};
\t\t${cfgListTarget} /* Build configuration list for PBXNativeTarget "AnimeRepublic" */ = {
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t${cfgTgtDebug} /* Debug */,
\t\t\t\t${cfgTgtRelease} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t};
/* End XCConfigurationList section */

/* Begin XCRemoteSwiftPackageReference section */
\t\t${kfPkgRef} /* XCRemoteSwiftPackageReference "Kingfisher" */ = {
\t\t\tisa = XCRemoteSwiftPackageReference;
\t\t\trepositoryURL = "https://github.com/onevcat/Kingfisher.git";
\t\t\trequirement = {
\t\t\t\tkind = upToNextMajorVersion;
\t\t\t\tminimumVersion = 8.0.0;
\t\t\t};
\t\t};
\t\t${ksPkgRef} /* XCRemoteSwiftPackageReference "KSPlayer" */ = {
\t\t\tisa = XCRemoteSwiftPackageReference;
\t\t\trepositoryURL = "https://github.com/kingslay/KSPlayer.git";
\t\t\trequirement = {
\t\t\t\tkind = exactVersion;
\t\t\t\tversion = 2.3.4;
\t\t\t};
\t\t};
\t\t${ffPkgRef} /* XCRemoteSwiftPackageReference "FFmpegKit" */ = {
\t\t\tisa = XCRemoteSwiftPackageReference;
\t\t\trepositoryURL = "https://github.com/kingslay/FFmpegKit.git";
\t\t\trequirement = {
\t\t\t\tkind = exactVersion;
\t\t\t\tversion = 6.1.3;
\t\t\t};
\t\t};
/* End XCRemoteSwiftPackageReference section */

/* Begin XCSwiftPackageProductDependency section */
\t\t${kfProduct} /* Kingfisher */ = {
\t\t\tisa = XCSwiftPackageProductDependency;
\t\t\tpackage = ${kfPkgRef} /* XCRemoteSwiftPackageReference "Kingfisher" */;
\t\t\tproductName = Kingfisher;
\t\t};
\t\t${ksProduct} /* KSPlayer */ = {
\t\t\tisa = XCSwiftPackageProductDependency;
\t\t\tpackage = ${ksPkgRef} /* XCRemoteSwiftPackageReference "KSPlayer" */;
\t\t\tproductName = KSPlayer;
\t\t};
\t\t${ffProduct} /* FFmpegKit */ = {
\t\t\tisa = XCSwiftPackageProductDependency;
\t\t\tpackage = ${ffPkgRef} /* XCRemoteSwiftPackageReference "FFmpegKit" */;
\t\t\tproductName = FFmpegKit;
\t\t};
/* End XCSwiftPackageProductDependency section */
\t};
\trootObject = ${projectId} /* Project object */;
}
`;

fs.mkdirSync(projDir, { recursive: true });
fs.writeFileSync(path.join(projDir, 'project.pbxproj'), pbx);
const schemeDir = path.join(projDir, 'xcshareddata', 'xcschemes');
fs.mkdirSync(schemeDir, { recursive: true });
const buildableRef = `<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="${targetId}" BuildableName="AnimeRepublic.app" BlueprintName="AnimeRepublic" ReferencedContainer="container:AnimeRepublic.xcodeproj"/>`;
const scheme = `<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1500" version="1.7">
   <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">
            ${buildableRef}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <LaunchAction buildConfiguration="Release" selectedDebuggerIdentifier="" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.PosixSpawn" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES">
      <BuildableProductRunnable runnableDebuggingMode="0">
         ${buildableRef}
      </BuildableProductRunnable>
   </LaunchAction>
   <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
`;
fs.writeFileSync(path.join(schemeDir, 'AnimeRepublic.xcscheme'), scheme);
console.log('wrote project.pbxproj with', swiftFiles.length, 'swift files:', swiftFiles.join(', '));
