import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const appDir = 'VRChatFriendTracker';
const testsDir = 'VRChatFriendTrackerTests';
const projectName = 'VRChatFriendTracker';
const projectPath = path.join(root, `${projectName}.xcodeproj`);

function walk(relativeDir) {
  const output = [];
  const visit = (relativePath) => {
    const absolutePath = path.join(root, relativePath);
    for (const entry of fs.readdirSync(absolutePath, { withFileTypes: true })) {
      const child = path.posix.join(relativePath.replaceAll('\\', '/'), entry.name);
      if (entry.isDirectory()) visit(child);
      else output.push(child);
    }
  };
  visit(relativeDir);
  return output.sort();
}

function id(key) {
  return crypto.createHash('md5').update(key).digest('hex').slice(0, 24).toUpperCase();
}

function quote(value) {
  return `"${String(value).replaceAll('\\', '\\\\').replaceAll('"', '\\"').replaceAll('\n', '\\n')}"`;
}

function propertyKey(key) {
  return /^[A-Za-z_][A-Za-z0-9_]*$/.test(key) ? key : quote(key);
}

function settingsBlock(settings) {
  return Object.entries(settings)
    .sort(([left], [right]) => left.localeCompare(right))
    .map(([key, value]) => {
      if (Array.isArray(value)) {
        return [
          `\t\t\t\t${propertyKey(key)} = (`,
          ...value.map((item) => `\t\t\t\t\t${quote(item)},`),
          '\t\t\t\t);',
        ].join('\n');
      }
      return `\t\t\t\t${propertyKey(key)} = ${quote(value)};`;
    })
    .join('\n');
}

const appSwiftFiles = walk(appDir).filter((file) => file.endsWith('.swift'));
const testSwiftFiles = walk(testsDir).filter((file) => file.endsWith('.swift'));
const assetCatalog = `${appDir}/Resources/Assets.xcassets`;
const infoPlist = `${appDir}/Resources/Info.plist`;

if (appSwiftFiles.length === 0 || testSwiftFiles.length === 0) {
  throw new Error('No Swift source files found');
}

const projectId = id('project');
const mainGroupId = id('group:main');
const appGroupId = id('group:app');
const resourcesGroupId = id('group:resources');
const testsGroupId = id('group:tests');
const productsGroupId = id('group:products');
const appTargetId = id('target:app');
const testTargetId = id('target:tests');
const appProductId = id('product:app');
const testProductId = id('product:tests');
const appSourcesPhaseId = id('phase:app:sources');
const appResourcesPhaseId = id('phase:app:resources');
const appFrameworksPhaseId = id('phase:app:frameworks');
const testSourcesPhaseId = id('phase:tests:sources');
const testResourcesPhaseId = id('phase:tests:resources');
const testFrameworksPhaseId = id('phase:tests:frameworks');
const dependencyId = id('dependency:tests->app');
const proxyId = id('proxy:tests->app');
const assetRefId = id(`fileref:${assetCatalog}`);
const assetBuildId = id(`buildfile:${assetCatalog}`);
const infoPlistRefId = id(`fileref:${infoPlist}`);

const fileRefId = (file) => id(`fileref:${file}`);
const buildFileId = (file) => id(`buildfile:${file}`);
const displayPath = (file) => file.replace(/^VRChatFriendTracker\//, '');
const displayName = (file) => path.posix.basename(file);

const appFileRefs = appSwiftFiles
  .map((file) => {
    const relative = displayPath(file);
    return `\t\t${fileRefId(file)} /* ${displayName(file)} */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ${quote(relative)}; sourceTree = "<group>"; };`;
  })
  .join('\n');

const testFileRefs = testSwiftFiles
  .map((file) => {
    const relative = file.replace(/^VRChatFriendTrackerTests\//, '');
    return `\t\t${fileRefId(file)} /* ${displayName(file)} */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ${quote(relative)}; sourceTree = "<group>"; };`;
  })
  .join('\n');

const appBuildFiles = appSwiftFiles
  .map((file) => {
    const comment = `${displayPath(file)} in Sources`;
    return `\t\t${buildFileId(file)} /* ${comment} */ = {isa = PBXBuildFile; fileRef = ${fileRefId(file)} /* ${displayName(file)} */; };`;
  })
  .join('\n');

const testBuildFiles = testSwiftFiles
  .map((file) => {
    const comment = `${displayName(file)} in Sources`;
    return `\t\t${buildFileId(file)} /* ${comment} */ = {isa = PBXBuildFile; fileRef = ${fileRefId(file)} /* ${displayName(file)} */; };`;
  })
  .join('\n');

const appSourceEntries = appSwiftFiles
  .map((file) => `\t\t\t\t${buildFileId(file)} /* ${displayPath(file)} in Sources */,`)
  .join('\n');
const testSourceEntries = testSwiftFiles
  .map((file) => `\t\t\t\t${buildFileId(file)} /* ${displayName(file)} in Sources */,`)
  .join('\n');

const projectDebugId = id('config:project:Debug');
const projectReleaseId = id('config:project:Release');
const appDebugId = id('config:app:Debug');
const appReleaseId = id('config:app:Release');
const testDebugId = id('config:tests:Debug');
const testReleaseId = id('config:tests:Release');
const projectConfigListId = id('configlist:project');
const appConfigListId = id('configlist:app');
const testConfigListId = id('configlist:tests');

const projectDebug = {
  ALWAYS_SEARCH_USER_PATHS: 'NO',
  CLANG_ENABLE_MODULES: 'YES',
  CLANG_ENABLE_OBJC_ARC: 'YES',
  COPY_PHASE_STRIP: 'NO',
  CURRENT_PROJECT_VERSION: '122',
  DEBUG_INFORMATION_FORMAT: 'dwarf',
  ENABLE_TESTABILITY: 'YES',
  ENABLE_USER_SCRIPT_SANDBOXING: 'YES',
  GCC_OPTIMIZATION_LEVEL: '0',
  IPHONEOS_DEPLOYMENT_TARGET: '17.0',
  MARKETING_VERSION: '1.8.7',
  ONLY_ACTIVE_ARCH: 'YES',
  SDKROOT: 'iphoneos',
  SUPPORTED_PLATFORMS: 'iphoneos iphonesimulator',
  SWIFT_ACTIVE_COMPILATION_CONDITIONS: 'DEBUG',
  SWIFT_OPTIMIZATION_LEVEL: '-Onone',
  SWIFT_STRICT_CONCURRENCY: 'minimal',
  SWIFT_VERSION: '5.0',
  TARGETED_DEVICE_FAMILY: '1,2',
};

const projectRelease = {
  ALWAYS_SEARCH_USER_PATHS: 'NO',
  CLANG_ENABLE_MODULES: 'YES',
  CLANG_ENABLE_OBJC_ARC: 'YES',
  COPY_PHASE_STRIP: 'NO',
  CURRENT_PROJECT_VERSION: '122',
  DEBUG_INFORMATION_FORMAT: 'dwarf-with-dsym',
  ENABLE_NS_ASSERTIONS: 'NO',
  ENABLE_USER_SCRIPT_SANDBOXING: 'YES',
  IPHONEOS_DEPLOYMENT_TARGET: '17.0',
  MARKETING_VERSION: '1.8.7',
  SDKROOT: 'iphoneos',
  SUPPORTED_PLATFORMS: 'iphoneos iphonesimulator',
  SWIFT_COMPILATION_MODE: 'wholemodule',
  SWIFT_OPTIMIZATION_LEVEL: '-O',
  SWIFT_STRICT_CONCURRENCY: 'minimal',
  SWIFT_VERSION: '5.0',
  TARGETED_DEVICE_FAMILY: '1,2',
  VALIDATE_PRODUCT: 'YES',
};

const appCommon = {
  ASSETCATALOG_COMPILER_APPICON_NAME: 'AppIcon',
  ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME: 'AccentColor',
  CODE_SIGN_STYLE: 'Automatic',
  CURRENT_PROJECT_VERSION: '122',
  DEVELOPMENT_TEAM: '',
  GENERATE_INFOPLIST_FILE: 'NO',
  INFOPLIST_FILE: `${appDir}/Resources/Info.plist`,
  IPHONEOS_DEPLOYMENT_TARGET: '17.0',
  LD_RUNPATH_SEARCH_PATHS: ['$(inherited)', '@executable_path/Frameworks'],
  MARKETING_VERSION: '1.8.7',
  PRODUCT_BUNDLE_IDENTIFIER: 'com.vrc.friendtracker.ios',
  PRODUCT_NAME: 'VRChatFriendTracker',
  SUPPORTED_PLATFORMS: 'iphoneos iphonesimulator',
  SUPPORTS_MACCATALYST: 'NO',
  SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD: 'NO',
  SWIFT_EMIT_LOC_STRINGS: 'YES',
  SWIFT_STRICT_CONCURRENCY: 'minimal',
  SWIFT_VERSION: '5.0',
  TARGETED_DEVICE_FAMILY: '1,2',
};

const appDebug = {
  ...appCommon,
  DEBUG_INFORMATION_FORMAT: 'dwarf',
  ENABLE_TESTABILITY: 'YES',
  SWIFT_ACTIVE_COMPILATION_CONDITIONS: 'DEBUG',
  SWIFT_OPTIMIZATION_LEVEL: '-Onone',
};

const appRelease = {
  ...appCommon,
  DEBUG_INFORMATION_FORMAT: 'dwarf-with-dsym',
  SWIFT_COMPILATION_MODE: 'wholemodule',
  SWIFT_OPTIMIZATION_LEVEL: '-O',
};

const testCommon = {
  BUNDLE_LOADER: '$(TEST_HOST)',
  CODE_SIGN_STYLE: 'Automatic',
  CURRENT_PROJECT_VERSION: '122',
  DEVELOPMENT_TEAM: '',
  GENERATE_INFOPLIST_FILE: 'YES',
  IPHONEOS_DEPLOYMENT_TARGET: '17.0',
  MARKETING_VERSION: '1.8.7',
  PRODUCT_BUNDLE_IDENTIFIER: 'com.vrc.friendtracker.ios.tests',
  PRODUCT_NAME: 'VRChatFriendTrackerTests',
  SWIFT_EMIT_LOC_STRINGS: 'NO',
  SWIFT_STRICT_CONCURRENCY: 'minimal',
  SWIFT_VERSION: '5.0',
  TARGETED_DEVICE_FAMILY: '1,2',
  TEST_HOST: '$(BUILT_PRODUCTS_DIR)/VRChatFriendTracker.app/VRChatFriendTracker',
};

const pbxproj = `// !$*UTF8*$!
{
\tarchiveVersion = 1;
\tclasses = {
\t};
\tobjectVersion = 56;
\tobjects = {

/* Begin PBXBuildFile section */
${appBuildFiles}
${testBuildFiles}
\t\t${assetBuildId} /* Assets.xcassets in Resources */ = {isa = PBXBuildFile; fileRef = ${assetRefId} /* Assets.xcassets */; };
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
\t\t${proxyId} /* PBXContainerItemProxy */ = {
\t\t\tisa = PBXContainerItemProxy;
\t\t\tcontainerPortal = ${projectId} /* Project object */;
\t\t\tproxyType = 1;
\t\t\tremoteGlobalIDString = ${appTargetId};
\t\t\tremoteInfo = VRChatFriendTracker;
\t\t};
/* End PBXContainerItemProxy section */

/* Begin PBXFileReference section */
\t\t${appProductId} /* VRChatFriendTracker.app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = VRChatFriendTracker.app; sourceTree = BUILT_PRODUCTS_DIR; };
\t\t${testProductId} /* VRChatFriendTrackerTests.xctest */ = {isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = VRChatFriendTrackerTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; };
${appFileRefs}
${testFileRefs}
\t\t${assetRefId} /* Assets.xcassets */ = {isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = "<group>"; };
\t\t${infoPlistRefId} /* Info.plist */ = {isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = "<group>"; };
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
\t\t${appFrameworksPhaseId} /* Frameworks */ = {
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
\t\t${testFrameworksPhaseId} /* Frameworks */ = {
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
\t\t${mainGroupId} = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t${appGroupId} /* VRChatFriendTracker */,
\t\t\t\t${testsGroupId} /* VRChatFriendTrackerTests */,
\t\t\t\t${productsGroupId} /* Products */,
\t\t\t);
\t\t\tsourceTree = "<group>";
\t\t};
\t\t${appGroupId} /* VRChatFriendTracker */ = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
${appSwiftFiles.map((file) => `\t\t\t\t${fileRefId(file)} /* ${displayName(file)} */,`).join('\n')}
\t\t\t\t${resourcesGroupId} /* Resources */,
\t\t\t);
\t\t\tpath = VRChatFriendTracker;
\t\t\tsourceTree = "<group>";
\t\t};
\t\t${resourcesGroupId} /* Resources */ = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t${assetRefId} /* Assets.xcassets */,
\t\t\t\t${infoPlistRefId} /* Info.plist */,
\t\t\t);
\t\t\tpath = Resources;
\t\t\tsourceTree = "<group>";
\t\t};
\t\t${testsGroupId} /* VRChatFriendTrackerTests */ = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
${testSwiftFiles.map((file) => `\t\t\t\t${fileRefId(file)} /* ${displayName(file)} */,`).join('\n')}
\t\t\t);
\t\t\tpath = VRChatFriendTrackerTests;
\t\t\tsourceTree = "<group>";
\t\t};
\t\t${productsGroupId} /* Products */ = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t${appProductId} /* VRChatFriendTracker.app */,
\t\t\t\t${testProductId} /* VRChatFriendTrackerTests.xctest */,
\t\t\t);
\t\t\tname = Products;
\t\t\tsourceTree = "<group>";
\t\t};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
\t\t${appTargetId} /* VRChatFriendTracker */ = {
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = ${appConfigListId} /* Build configuration list for PBXNativeTarget "VRChatFriendTracker" */;
\t\t\tbuildPhases = (
\t\t\t\t${appSourcesPhaseId} /* Sources */,
\t\t\t\t${appFrameworksPhaseId} /* Frameworks */,
\t\t\t\t${appResourcesPhaseId} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = VRChatFriendTracker;
\t\t\tproductName = VRChatFriendTracker;
\t\t\tproductReference = ${appProductId} /* VRChatFriendTracker.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t};
\t\t${testTargetId} /* VRChatFriendTrackerTests */ = {
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = ${testConfigListId} /* Build configuration list for PBXNativeTarget "VRChatFriendTrackerTests" */;
\t\t\tbuildPhases = (
\t\t\t\t${testSourcesPhaseId} /* Sources */,
\t\t\t\t${testFrameworksPhaseId} /* Frameworks */,
\t\t\t\t${testResourcesPhaseId} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t\t${dependencyId} /* PBXTargetDependency */,
\t\t\t);
\t\t\tname = VRChatFriendTrackerTests;
\t\t\tproductName = VRChatFriendTrackerTests;
\t\t\tproductReference = ${testProductId} /* VRChatFriendTrackerTests.xctest */;
\t\t\tproductType = "com.apple.product-type.bundle.unit-test";
\t\t};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\t${projectId} /* Project object */ = {
\t\t\tisa = PBXProject;
\t\t\tattributes = {
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1600;
\t\t\t\tLastUpgradeCheck = 1600;
\t\t\t\tTargetAttributes = {
\t\t\t\t\t${appTargetId} = {
\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;
\t\t\t\t\t};
\t\t\t\t\t${testTargetId} = {
\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;
\t\t\t\t\t\tTestTargetID = ${appTargetId};
\t\t\t\t\t};
\t\t\t\t};
\t\t\t};
\t\t\tbuildConfigurationList = ${projectConfigListId} /* Build configuration list for PBXProject "VRChatFriendTracker" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tBase,
\t\t\t);
\t\t\tmainGroup = ${mainGroupId};
\t\t\tproductRefGroup = ${productsGroupId} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t${appTargetId} /* VRChatFriendTracker */,
\t\t\t\t${testTargetId} /* VRChatFriendTrackerTests */,
\t\t\t);
\t\t};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
\t\t${appResourcesPhaseId} /* Resources */ = {
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t\t${assetBuildId} /* Assets.xcassets in Resources */,
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
\t\t${testResourcesPhaseId} /* Resources */ = {
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
\t\t${appSourcesPhaseId} /* Sources */ = {
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
${appSourceEntries}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
\t\t${testSourcesPhaseId} /* Sources */ = {
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
${testSourceEntries}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
\t\t${dependencyId} /* PBXTargetDependency */ = {
\t\t\tisa = PBXTargetDependency;
\t\t\ttarget = ${appTargetId} /* VRChatFriendTracker */;
\t\t\ttargetProxy = ${proxyId} /* PBXContainerItemProxy */;
\t\t};
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
\t\t${projectDebugId} /* Debug */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
${settingsBlock(projectDebug)}
\t\t\t};
\t\t\tname = Debug;
\t\t};
\t\t${projectReleaseId} /* Release */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
${settingsBlock(projectRelease)}
\t\t\t};
\t\t\tname = Release;
\t\t};
\t\t${appDebugId} /* Debug */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
${settingsBlock(appDebug)}
\t\t\t};
\t\t\tname = Debug;
\t\t};
\t\t${appReleaseId} /* Release */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
${settingsBlock(appRelease)}
\t\t\t};
\t\t\tname = Release;
\t\t};
\t\t${testDebugId} /* Debug */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
${settingsBlock(testCommon)}
\t\t\t};
\t\t\tname = Debug;
\t\t};
\t\t${testReleaseId} /* Release */ = {
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {
${settingsBlock(testCommon)}
\t\t\t};
\t\t\tname = Release;
\t\t};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
\t\t${projectConfigListId} /* Build configuration list for PBXProject "VRChatFriendTracker" */ = {
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t${projectDebugId} /* Debug */,
\t\t\t\t${projectReleaseId} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t};
\t\t${appConfigListId} /* Build configuration list for PBXNativeTarget "VRChatFriendTracker" */ = {
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t${appDebugId} /* Debug */,
\t\t\t\t${appReleaseId} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t};
\t\t${testConfigListId} /* Build configuration list for PBXNativeTarget "VRChatFriendTrackerTests" */ = {
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t${testDebugId} /* Debug */,
\t\t\t\t${testReleaseId} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t};
/* End XCConfigurationList section */
\t};
\trootObject = ${projectId} /* Project object */;
}
`;

const scheme = `<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "${appTargetId}"
               BuildableName = "VRChatFriendTracker.app"
               BlueprintName = "VRChatFriendTracker"
               ReferencedContainer = "container:VRChatFriendTracker.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES"
      shouldAutocreateTestPlan = "YES">
      <Testables>
         <TestableReference
            skipped = "NO"
            parallelizable = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "${testTargetId}"
               BuildableName = "VRChatFriendTrackerTests.xctest"
               BlueprintName = "VRChatFriendTrackerTests"
               ReferencedContainer = "container:VRChatFriendTracker.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "${appTargetId}"
            BuildableName = "VRChatFriendTracker.app"
            BlueprintName = "VRChatFriendTracker"
            ReferencedContainer = "container:VRChatFriendTracker.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "${appTargetId}"
            BuildableName = "VRChatFriendTracker.app"
            BlueprintName = "VRChatFriendTracker"
            ReferencedContainer = "container:VRChatFriendTracker.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration = "Debug"/>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES"/>
</Scheme>
`;

fs.mkdirSync(path.join(projectPath, 'xcshareddata', 'xcschemes'), { recursive: true });
fs.writeFileSync(path.join(projectPath, 'project.pbxproj'), pbxproj);
fs.writeFileSync(
  path.join(projectPath, 'xcshareddata', 'xcschemes', `${projectName}.xcscheme`),
  scheme,
);
console.log(`Generated ${path.relative(root, projectPath)} with ${appSwiftFiles.length} app sources and ${testSwiftFiles.length} test sources.`);
