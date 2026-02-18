# MUN-000 / STORY-007: Multi-Platform SDKs

**Epic:** MUN-000 — Fundação Muninn | **Status:** Draft | **Estimativa:** 4 semanas | **Bloqueado por:** STORY-001 through STORY-006

## 1. Objetivo

Distribuir o Muninn SDK em 4 plataformas com compilação nativa:
1. **Kotlin (Android)** — via Maven + AAR library
2. **Swift (iOS)** — via CocoaPods + XCFramework
3. **C++17 (Linux PoA)** — via CMake + static/shared library
4. **Node.js (Backend)** — via npm + TypeScript bindings

Cada plataforma deve ter:
- Platform-specific device attestation (Play Integrity, App Attest)
- Native key storage (Keystore, Secure Enclave, OpenSSL)
- Integration tests + sample apps

---

## 2. Especificação

### 2.1 Build Artifacts

| Plataforma | Linguagem | Package Manager | Artifact | Min Version |
|-----------|-----------|-----------------|----------|------------|
| Android | Kotlin | Maven | `com.bifrost:muninn-android:3.0.0.aar` | Android 8.0 |
| iOS | Swift | CocoaPods | `pod 'Muninn', '3.0.0'` | iOS 13+ |
| Linux PoA | C++17 | CMake | `libmuninn.so` / `libmuninn.a` | GCC 10+ |
| Node.js | TypeScript | npm | `@bifrost/muninn-node@3.0.0` | Node 18+ |

### 2.2 Android (Kotlin)

**pom.xml:**
```xml
<groupId>com.bifrost</groupId>
<artifactId>muninn-android</artifactId>
<version>3.0.0</version>
<packaging>aar</packaging>

<dependencies>
  <dependency>
    <groupId>androidx.security</groupId>
    <artifactId>security-crypto</artifactId>
    <version>1.1.0-alpha06</version>
  </dependency>
  <dependency>
    <groupId>com.google.android.gms</groupId>
    <artifactId>play-services-integrity</artifactId>
    <version>1.1.0</version>
  </dependency>
  <dependency>
    <groupId>com.google.protobuf</groupId>
    <artifactId>protobuf-kotlin</artifactId>
    <version>3.21.9</version>
  </dependency>
</dependencies>
```

**Usage:**
```kotlin
import com.bifrost.muninn.MuninnClient

val client = MuninnClient.Builder()
  .merchantId("123456789012345")
  .platform("android")
  .attestationProvider(PlayIntegrityAttestationProvider())
  .build()

val response = client.submitTransaction(transactionData)
```

### 2.3 iOS (Swift)

**Podspec:**
```ruby
Pod::Spec.new do |spec|
  spec.name = 'Muninn'
  spec.version = '3.0.0'
  spec.platform = :ios, '13.0'
  spec.source = { git: 'https://github.com/bifrost/muninn-ios.git', tag: spec.version }

  spec.dependency 'Protobuf'
  spec.dependency 'OpenSSL-Universal'
  spec.dependency 'SQLCipher'

  spec.vendored_frameworks = 'Frameworks/Muninn.xcframework'
end
```

**Usage:**
```swift
import Muninn

let client = MuninnClient(
  merchantId: "123456789012345",
  platform: .ios,
  attestationProvider: AppAttestProvider()
)

let response = try await client.submitTransaction(transactionData)
```

### 2.4 Linux PoA (C++17)

**CMakeLists.txt:**
```cmake
project(muninn CXX)
set(CMAKE_CXX_STANDARD 17)

add_library(muninn SHARED
  src/router.cpp
  src/security.cpp
  src/journal.cpp
)

target_link_libraries(muninn
  openssl
  sqlite3
  protobuf
)

install(TARGETS muninn DESTINATION lib)
install(DIRECTORY include/muninn DESTINATION include)
```

**Usage (C++):**
```cpp
#include <muninn/client.h>

using namespace bifrost::muninn;

MuninnClient client("123456789012345", Platform::LINUX_POS);
auto response = client.submit_transaction(transaction_data);
```

### 2.5 Node.js (TypeScript)

**package.json:**
```json
{
  "name": "@bifrost/muninn-node",
  "version": "3.0.0",
  "types": "dist/index.d.ts",
  "main": "dist/index.js",
  "dependencies": {
    "protobuf": "^6.11.0",
    "axios": "^1.4.0"
  }
}
```

**Usage (TypeScript):**
```typescript
import { MuninnClient } from '@bifrost/muninn-node';

const client = new MuninnClient({
  merchantId: '123456789012345',
  platform: 'nodejs'
});

const response = await client.submitTransaction(transactionData);
```

---

## 3. Device Attestation per Platform

| Plataforma | API | Implementation | Risk Level |
|-----------|-----|-----------------|-----------|
| Android | Google Play Integrity | PlayIntegrityAttestationProvider | Low (Google managed) |
| iOS | App Attest / DeviceCheck | AppAttestAttestationProvider | Low (Apple managed) |
| Linux PoA | TPM 2.0 (optional) | TPMAttestationProvider | Medium (device specific) |
| Node.js | None (server-side) | NoOpAttestationProvider | High (no device trust) |

---

## 4. Release Process

```
1. Compile C++ core (shared library)
   ├── muninn_core.so (Linux)
   ├── libmuninn.a (static for embedding)
   └── muninn.framework (iOS)

2. Build language bindings
   ├── Android (Kotlin wrapper + AAR)
   ├── iOS (Swift wrapper + XCFramework)
   ├── Node.js (TypeScript + native bindings)
   └── C++ (headers + CMakeLists.txt)

3. Package for distribution
   ├── Maven Central (Android)
   ├── CocoaPods (iOS)
   ├── npm Registry (Node.js)
   └── GitHub Releases (C++)

4. Documentation + samples
   ├── Android sample app
   ├── iOS sample app
   ├── Linux PoA example
   └── Node.js example
```

---

## 5. Critérios de Aceitação (Gherkin)

```gherkin
Feature: Multi-Platform SDKs

Scenario: Android AAR distribution
  Given SDK is built and published to Maven Central
  When developer adds dependency to Android project
  Then AAR is downloaded
    And integration tests pass
    And sample app runs without errors

Scenario: iOS CocoaPods distribution
  Given SDK is published to CocoaPods registry
  When developer runs `pod install`
  Then XCFramework is downloaded
    And sample app compiles and runs
    And mTLS handshake works

Scenario: Linux C++ compilation
  Given CMakeLists.txt is provided
  When developer runs cmake && make
  Then libmuninn.so is built
    And headers are installed in /usr/include/muninn
    And sample executable links correctly

Scenario: Node.js npm distribution
  Given SDK is published to npm registry
  When developer runs npm install @bifrost/muninn-node
  Then package is downloaded
    And TypeScript definitions are available
    And sample Node.js script runs

Scenario: Device attestation - Android
  Given Play Integrity API is available
  When SDK initializes on Android
  Then IntegrityToken is obtained automatically
    And sent in every transaction header
    And backend validates with Google

Scenario: Device attestation - iOS
  Given App Attest is available on iOS 14+
  When SDK initializes on iOS
  Then attestation challenge is generated
    And assertion is created and sent
    And backend validates with Apple
```

---

## 6. Sub-tarefas

- [ ] 6.1: Build C++17 core library (multi-platform)
- [ ] 6.2: Android: Kotlin wrapper + AAR build
- [ ] 6.3: Android: Play Integrity integration
- [ ] 6.4: iOS: Swift wrapper + XCFramework build
- [ ] 6.5: iOS: App Attest integration
- [ ] 6.6: Linux: CMake build system + static/shared libs
- [ ] 6.7: Node.js: TypeScript bindings + native modules
- [ ] 6.8: Publish to Maven Central (Android)
- [ ] 6.9: Publish to CocoaPods (iOS)
- [ ] 6.10: Publish to npm Registry (Node.js)
- [ ] 6.11: Sample apps (full end-to-end examples)
- [ ] 6.12: Performance benchmarks (startup time, latency)

---

## 7. Dependencies

- **Bloqueia:** STORY-008 (Observability)
- **Depende de:** STORY-001 through STORY-006 (All core features)

---

## 8. Distribution Checklist

- [ ] All SDKs tagged with version 3.0.0
- [ ] Changelog documented (CHANGELOG.md)
- [ ] Sample apps run successfully
- [ ] Integration tests pass on all platforms
- [ ] Documentation updated (API docs, guides)
- [ ] Performance targets met (startup < 100ms)
- [ ] Security audit completed
- [ ] Release notes published
