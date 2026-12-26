"""Procedural PBR materials for the GT1 rebuild (no reference textures used)."""
import bpy


def _mat(name, base=(0.8, 0.8, 0.8), metallic=0.0, roughness=0.4, coat=0.0,
         coat_rough=0.03, alpha=1.0, emission=None, emission_strength=0.0,
         transmission=0.0, ior=1.45, bump_scale=0.0, bump_strength=0.0,
         noise_rough=0.0, specular=0.5, viewport=None):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    out = nt.nodes.get("Material Output")

    def setv(key, val):
        if key in bsdf.inputs:
            bsdf.inputs[key].default_value = val

    setv("Base Color", (*base, 1.0))
    setv("Metallic", metallic)
    setv("Roughness", roughness)
    setv("IOR", ior)
    setv("Alpha", alpha)
    setv("Specular IOR Level", specular)
    if coat > 0:
        setv("Coat Weight", coat)
        setv("Coat Roughness", coat_rough)
        setv("Coat IOR", 1.5)
    if emission is not None:
        setv("Emission Color", (*emission, 1.0))
        setv("Emission Strength", emission_strength)
    if transmission > 0:
        setv("Transmission Weight", transmission)
    try:
        setv("Thin Wall", True if (transmission > 0 and alpha < 1.0) else False)
    except Exception:
        pass

    tex = None
    if bump_scale > 0 or noise_rough > 0:
        tc = nt.nodes.new("ShaderNodeTexCoord")
        tc.location = (-640, -180)
        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.location = (-420, -180)
        noise.inputs["Scale"].default_value = bump_scale if bump_scale > 0 else 12.0
        noise.inputs["Detail"].default_value = 3.0
        noise.inputs["Roughness"].default_value = 0.55
        nt.links.new(tc.outputs["Object"], noise.inputs["Vector"])
        if bump_scale > 0:
            bump = nt.nodes.new("ShaderNodeBump")
            bump.location = (-180, -220)
            bump.inputs["Strength"].default_value = bump_strength
            bump.inputs["Distance"].default_value = 0.003
            nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
            nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
        if noise_rough > 0:
            # subtle roughness modulation so large surfaces aren't CG-perfect
            ramp = nt.nodes.new("ShaderNodeMapRange")
            ramp.location = (-200, 40)
            ramp.inputs["From Min"].default_value = 0.25
            ramp.inputs["From Max"].default_value = 0.75
            ramp.inputs["To Min"].default_value = max(0.0, roughness - noise_rough)
            ramp.inputs["To Max"].default_value = min(1.0, roughness + noise_rough)
            nt.links.new(noise.outputs["Fac"], ramp.inputs["Value"])
            nt.links.new(ramp.outputs["Result"], bsdf.inputs["Roughness"])

    if viewport is None:
        viewport = (*base, 1.0)
    mat.diffuse_color = viewport
    mat.roughness = roughness
    mat.metallic = metallic
    return mat


def _carbon(name="Carbon_Weave", scale=95.0, roughness=0.62, coat=0.0, tint=(1, 1, 1)):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Coat Weight"].default_value = coat
    bsdf.inputs["Coat Roughness"].default_value = 0.25
    bsdf.inputs["Specular IOR Level"].default_value = 0.105

    tc = nt.nodes.new("ShaderNodeTexCoord")
    tc.location = (-900, 60)
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.location = (-700, 60)
    mp.inputs["Rotation"].default_value = (0.0, 0.0, 0.785398)
    mp.inputs["Scale"].default_value = (scale, scale, scale)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])

    chk = nt.nodes.new("ShaderNodeTexChecker")
    chk.location = (-460, 100)
    chk.inputs["Scale"].default_value = 1.35
    chk.inputs["Color1"].default_value = (0.0045 * tint[0], 0.005 * tint[1], 0.006 * tint[2], 1)
    chk.inputs["Color2"].default_value = (0.020 * tint[0], 0.022 * tint[1], 0.027 * tint[2], 1)
    nt.links.new(mp.outputs["Vector"], chk.inputs["Vector"])
    nt.links.new(chk.outputs["Color"], bsdf.inputs["Base Color"])

    bump = nt.nodes.new("ShaderNodeBump")
    bump.location = (-220, -160)
    bump.inputs["Strength"].default_value = 0.22
    bump.inputs["Distance"].default_value = 0.0015
    nt.links.new(chk.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    mat.diffuse_color = (0.02, 0.022, 0.026, 1)
    mat.roughness = roughness
    mat.metallic = 0.25
    return mat


def _anodized_red(name="Anodized_Red"):
    return _mat(name, base=(0.52, 0.018, 0.012), metallic=0.85, roughness=0.24, coat=0.5,
                viewport=(0.65, 0.03, 0.02, 1))


def build_materials():
    M = {}
    # --- exterior paint: Porsche Speed Yellow, clear coated ------------------
    M["Paint_Yellow"] = _mat("Paint_SpeedYellow", base=(0.66, 0.38, 0.004), metallic=0.06,
                             roughness=0.20, coat=1.0, coat_rough=0.02, specular=0.55,
                             noise_rough=0.015, bump_scale=380, bump_strength=0.015,
                             viewport=(0.95, 0.72, 0.06, 1))
    M["Carbon_Weave"] = _carbon("Carbon_Weave")
    M["Carbon_Matte"] = _mat("Carbon_Matte", base=(0.012, 0.013, 0.016), metallic=0.0,
                             roughness=0.58, coat=0.0, specular=0.12, bump_scale=150, bump_strength=0.08,
                             viewport=(0.03, 0.03, 0.035, 1))
    M["Trim_Black"] = _mat("Trim_Black_Plastic", base=(0.010, 0.011, 0.013),
                           metallic=0.0, roughness=0.54, coat=0.0, specular=0.14,
                           noise_rough=0.03, bump_scale=260, bump_strength=0.05,
                           viewport=(0.02, 0.02, 0.025, 1))
    M["Rubber_Trim"] = _mat("Rubber_Trim", base=(0.011, 0.011, 0.012), metallic=0.0,
                            roughness=0.62, coat=0.0)
    M["Intake_Dark"] = _mat("Intake_Dark", base=(0.003, 0.003, 0.004), metallic=0.0,
                            roughness=0.78, coat=0.0, specular=0.07,
                            viewport=(0.01, 0.01, 0.012, 1))
    # intake / grille slats: dark gunmetal with a satin sheen. Previously the slats
    # were Trim_Black / Carbon_Matte on top of Intake_Dark - three near-identical
    # blacks, so every grille read as one flat black sticker. A slightly lighter
    # metal at roughness 0.30 catches sky highlights and separates blade from mesh.
    M["Intake_Slat"] = _mat("Intake_Slat", base=(0.052, 0.055, 0.062), metallic=0.82,
                            roughness=0.30, coat=0.15, coat_rough=0.08, specular=0.6,
                            viewport=(0.11, 0.12, 0.13, 1))
    M["Tire_Rubber"] = _mat("Tire_Rubber", base=(0.016, 0.016, 0.017), metallic=0.0,
                            roughness=0.76, specular=0.32, bump_scale=190, bump_strength=0.22,
                            viewport=(0.03, 0.03, 0.03, 1))
    M["Rim_Silver"] = _mat("Rim_Silver", base=(0.80, 0.81, 0.83), metallic=0.88,
                           roughness=0.36, coat=0.0, specular=0.55,
                           viewport=(0.76, 0.77, 0.79, 1))
    M["Rim_Silver_Bright"] = _mat("Rim_Silver_Bright", base=(0.82, 0.83, 0.85), metallic=1.0,
                                  roughness=0.09)
    M["Rim_Barrel_Dark"] = _mat("Rim_Barrel_Dark", base=(0.08, 0.082, 0.088), metallic=0.85,
                                roughness=0.36)
    M["Chrome"] = _mat("Chrome_Polished", base=(0.86, 0.87, 0.9), metallic=1.0,
                       roughness=0.045, viewport=(0.85, 0.86, 0.88, 1))
    M["Aluminum_Satin"] = _mat("Aluminum_Satin", base=(0.58, 0.60, 0.63), metallic=1.0,
                               roughness=0.28)
    M["Metal_Dark"] = _mat("Metal_Dark", base=(0.045, 0.047, 0.052), metallic=0.8,
                           roughness=0.42, bump_scale=120, bump_strength=0.04)
    M["Brake_Disc"] = _mat("Brake_Disc_Steel", base=(0.46, 0.46, 0.48), metallic=1.0,
                           roughness=0.33, noise_rough=0.08, bump_scale=220, bump_strength=0.05)
    M["Brake_Hat"] = _mat("Brake_Hat", base=(0.10, 0.10, 0.11), metallic=0.85, roughness=0.38)
    M["Brake_Caliper_Red"] = _mat("Brake_Caliper_Red", base=(0.55, 0.016, 0.012),
                                  metallic=0.3, roughness=0.26, coat=0.9, coat_rough=0.05,
                                  viewport=(0.7, 0.03, 0.02, 1))
    M["Anodized_Red"] = _anodized_red()
    M["Anodized_Gold"] = _mat("Anodized_Gold", base=(0.72, 0.42, 0.06), metallic=0.9,
                              roughness=0.24, coat=0.4)

    # glass: alpha-based thin tinted glazing (robust in Cycles, keeps interior readable)
    M["Glass_Tinted"] = _mat("Glass_Tinted_Auto", base=(0.018, 0.024, 0.034), metallic=0.0,
                             roughness=0.025, coat=1.0, coat_rough=0.01, alpha=0.72,
                             ior=1.52, specular=0.8, viewport=(0.05, 0.08, 0.11, 0.75))
    M["Glass_Windscreen"] = _mat("Glass_Windscreen", base=(0.016, 0.022, 0.032), metallic=0.0,
                                 roughness=0.02, coat=1.0, coat_rough=0.008, alpha=0.64,
                                 ior=1.52, specular=0.85, viewport=(0.05, 0.08, 0.11, 0.7))
    M["Mirror_Glass"] = _mat("Mirror_Glass", base=(0.82, 0.84, 0.87), metallic=1.0,
                             roughness=0.02)
    M["Headlight_Lens"] = _mat("Headlight_ClearLens", base=(0.9, 0.93, 1.0), metallic=0.0,
                               roughness=0.01, transmission=0.94, ior=1.5, alpha=0.55,
                               coat=0.6, viewport=(0.8, 0.88, 1.0, 0.5))
    M["Headlight_Emitter"] = _mat("Headlight_Projector", base=(0.85, 0.9, 1.0), metallic=0.4,
                                  roughness=0.06, emission=(0.8, 0.88, 1.0),
                                  emission_strength=1.6)
    M["Indicator_Amber"] = _mat("Indicator_Amber", base=(0.9, 0.30, 0.02), metallic=0.0,
                                roughness=0.08, coat=1.0, emission=(1.0, 0.28, 0.02),
                                emission_strength=0.7, alpha=0.85)
    M["Tail_Red"] = _mat("TailLight_Red", base=(0.26, 0.002, 0.001), metallic=0.0,
                         roughness=0.08, coat=1.0, emission=(0.75, 0.006, 0.0015),
                         emission_strength=0.16, viewport=(0.7, 0.03, 0.02, 1))
    M["Tail_Amber"] = _mat("TailLight_Amber", base=(0.42, 0.050, 0.001), metallic=0.0,
                           roughness=0.08, coat=1.0, emission=(0.95, 0.055, 0.002),
                           emission_strength=0.20, viewport=(0.85, 0.2, 0.02, 1))
    M["Tail_Led"] = _mat("TailLight_LED_Bar", base=(0.75, 0.06, 0.01), metallic=0.0,
                         roughness=0.2, emission=(1.0, 0.06, 0.006), emission_strength=0.55,
                         viewport=(1.0, 0.3, 0.15, 1))
    M["Banner_Black"] = _mat("Banner_Black_Vinyl", base=(0.008, 0.009, 0.011),
                             metallic=0.0, roughness=0.52, coat=0.0, specular=0.13,
                             viewport=(0.015, 0.015, 0.018, 1))
    M["Door_Seam"] = _mat("Door_Seam", base=(0.045, 0.046, 0.05), metallic=0.0,
                          roughness=0.55, coat=0.0)

    # interior
    M["Leather_Black"] = _mat("Interior_Leather_Black", base=(0.022, 0.022, 0.024),
                              metallic=0.0, roughness=0.56, coat=0.1,
                              bump_scale=240, bump_strength=0.12)
    M["Alcantara_Charcoal"] = _mat("Interior_Alcantara_Charcoal", base=(0.045, 0.046, 0.05),
                                   metallic=0.0, roughness=0.78, bump_scale=420,
                                   bump_strength=0.18)
    M["Accent_Red"] = _mat("Interior_Accent_Red", base=(0.36, 0.022, 0.018), metallic=0.0,
                           roughness=0.6)
    M["Interior_GaugeFace"] = _mat("Interior_GaugeFace", base=(0.012, 0.012, 0.012),
                                   metallic=0.0, roughness=0.3, coat=0.6)
    M["Interior_GaugeNeedle"] = _mat("Interior_GaugeNeedle", base=(0.85, 0.18, 0.02),
                                     metallic=0.0, roughness=0.4,
                                     emission=(1.0, 0.22, 0.02), emission_strength=0.8)
    M["Harness_Yellow"] = _mat("Interior_Harness_Yellow", base=(0.72, 0.48, 0.03),
                               metallic=0.0, roughness=0.7)

    # license plate base: Godot 侧会换成印着车牌号的贴图材质（CarPlate），这里只给中性白板
    M["Plate_Base"] = _mat("Plate_Base", base=(0.82, 0.84, 0.86), metallic=0.0, roughness=0.38,
                           coat=0.5, coat_rough=0.05, viewport=(0.86, 0.88, 0.90, 1))

    # studio / ground
    M["Studio_Cyclorama"] = _mat("Studio_Cyclorama", base=(0.50, 0.51, 0.535), metallic=0.0,
                                 roughness=0.80, specular=0.3,
                                 viewport=(0.72, 0.73, 0.75, 1))
    M["Studio_Floor"] = _mat("Studio_Floor", base=(0.47, 0.48, 0.50), metallic=0.0,
                             roughness=0.55, specular=0.35)
    return M
