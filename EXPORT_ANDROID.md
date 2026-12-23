# Stage 6: Mobile Polish & Android Export Guide (`RoamDrive`)

## 1. Performance Optimizations Already Built In
- **Mobile Renderer + ETC2/ASTC textures** (`project.godot`).
- **Occlusion culling enabled** (`rendering/occlusion_culling/use_occlusion_culling=true`).
- **LOD / Distance Culling**: `visibility_range_end` applied to buildings (`270 m`), trees (`210 m`), streetlamps (`190–220 m`), crash arena props (`180–240 m`), and AI traffic (`210–230 m`).
- **Pure-2D `_draw()` Minimap**: zero second `SubViewport` camera pass.
- **Shared meshes & materials** across repeated roads, trees, lamps, buildings, and barrels.
- **Dynamic Graphics Quality (`Low` / `Medium` / `High`)** in Settings (`SaveManager` + `main.gd`):
  - `Low`: shadows off, `0.8x` 3D scale, `14` smoke particles/wheel.
  - `Medium`: single orthogonal shadow map (`75 m`), `1.0x` scale, `24` smoke particles.
  - `High`: 2-split shadows (`135 m`), `2x MSAA`, `32` smoke particles.
- **Baked procedural audio**: `AudioStreamWAV` loops synthesized once at startup (no per-frame `AudioStreamGenerator` CPU cost).
- **Debris cleanup**: detached `RigidBody3D` doors/bumpers/hood auto-free after `14 s`.

### Optional Editor Baking Steps for Even Higher FPS
1. **Static Lightmap Baking (for final custom maps):**
   - Select static `MeshInstance3D` nodes -> set `Global Illumination → Mode` to `Static`.
   - Add a `LightmapGI` node to `main.tscn`, switch `Quality` to `Medium`, and click **Bake Lightmaps**.
2. **Manual Occluders:**
   - Add `OccluderInstance3D` boxes inside tall city buildings (Editor: **Bake Occluder** or use `BoxOccluder3D`) to skip rendering traffic/props hidden behind towers.
3. **Target 60 FPS Check:**
   - On Android, profile with **Debug → Profiler / Monitors** (`Remote Deploy`). Keep draw calls `< 250` and shadows off or single-split on mid-range phones.

---

## 2. Android Export Setup (Godot 4)

### Prerequisites
1. Install **OpenJDK 17** and **Android SDK** (Command-line tools, Platform-Tools, Build-Tools, and SDK Platform matching Godot's target API level, usually API 34/35).
2. In Godot: **Editor → Manage Export Templates → Download and Install**.
3. In Godot: **Editor → Editor Settings → Export → Android**, set **Java SDK Path** and **Android SDK Path**.

### Generate a Release Keystore
Run once in a terminal (keep this file & passwords safe — never commit to git):
```bash
keytool -v -genkey -keystore roamdrive-release.keystore \
  -alias roamdrive -keyalg RSA -keysize 2048 -validity 10000
```

### Configure Export Preset
1. Open **Project → Export → Add… → Android**.
2. Set:
   - **Export Format**: `Export AAB` (Google Play) or `Export APK` (direct sideload testing).
   - **Architectures**: enable `arm64-v8a` (required for Google Play; optionally add `armeabi-v7a` for older phones).
   - **Package → Unique Name**: e.g. `com.yourstudio.roamdrive`
   - **Package → Version Code / Name**: `1` / `1.0.0`
   - **Screen → Orientation**: `Landscape`
   - **Keystore → Release**: point to `roamdrive-release.keystore`, enter alias `roamdrive` and passwords.
3. **Permissions**:
   - No dangerous permissions required! Leave Storage/Camera/Location **unchecked**.
   - Only enable `INTERNET` and `ACCESS_NETWORK_STATE` **if** you integrate a real ad SDK.
4. Click **Export Project…** to produce your `.aab` or `.apk`.

---

## 3. Hooking Up Real Rewarded Ads (Optional)
`scripts/ad_manager.gd` is already wired into **Main Menu** and **Garage** as a safe placeholder (`simulate_ads = true`).
To plug in **AdMob**:
1. Install a Godot 4 AdMob Android plugin under `res://addons/`.
2. Set `simulate_ads = false` in `AdManager`.
3. Inside `AdManager._show_real_rewarded_ad(amount)`, call the plugin's rewarded-ad loader/show method and invoke `_complete_reward(amount)` inside its `on_user_earned_reward` callback.
4. Add `INTERNET` / `ACCESS_NETWORK_STATE` permissions and your AdMob App ID in the Android export preset (plus UMP consent prompt for EEA/UK users).
