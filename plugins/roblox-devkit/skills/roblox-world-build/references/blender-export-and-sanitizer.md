# Headless Blender Export & Mesh Hygiene (Linux VM)

## Headless Blender Setup (Opt-In per Lean Kit Rule)

Install only when an MVP requires custom 3D meshes:
```bash
bash scripts/setup-cloud-env.sh --with-blender
```

## Export Standards

- **Scale**: `1 Blender unit = 1 Roblox stud`.
- **Format**: Prefer `.glb` (`export_yup=True`, `export_apply=True`); fallback `.fbx` (`axis_forward='-Z'`, `axis_up='Y'`, `global_scale=0.01`, `bake_space_transform=False`).
- **Pivots**: Bottom-center (props) or grid corner (modular walls/floors) at world origin `(0, 0, 0)`.
- **Geometry cap**: Hard ceiling `<= 20,000` triangles per mesh; aim for `<= 1,500` tris for repeating architectural pieces and mobile props.
- **Materials**: Single material slot per mesh object; bake vertex colors or pack CC0 PBR maps (`<= 1024x1024`, mobile-friendly `512x512` for small props).

## Phone Visual Sign-Off Contact Sheet

Before calling `open-cloud.mjs upload-mesh`, render a quick 4-angle orthographic/perspective PNG grid (`front`, `side`, `3/4`, `wireframe/bounds`) via headless Blender and present it to the user so they can approve the silhouette on their phone without burning Roblox monthly asset quotas.

## Collision Proxies & World Hygiene

- Set detailed decorative `MeshPart`s to `CanCollide = false`, `CanQuery = false`, `CanTouch = false`, `CastShadow = false`, `CollisionFidelity = Enum.CollisionFidelity.Box`.
- Attach invisible anchored `Part` box proxies (`Transparency = 1`, `CanCollide = true`) for gameplay walls, floors, and obstacles.
- Never import unverified third-party scripts or `PackageLink` instances into compiled `.rbxm`/`.rbxl` builds.
