"""Fit checks against the actual STL exports. Run with python src/validate.py.

Lengths are mm. A is face up in the assembly, the arm runs along Y, and B
is behind the arm. The body of the microphone and the monitor pivot are
unknown. This is a geometric test only, without loads or material ratings.
"""
import sys
sys.dont_write_bytecode = True
import hashlib
import json
import math
from itertools import combinations, product
import numpy as np
import trimesh
from geometry import OUT, C, M, md, shift, box, cyl
from mount import (ARM_W, ARM_T, PAD, REACH, PLATE, LENGTH, CORE, SPAN, FRONT,
                   TIE_Y, TUBE_Z, stadium3)

TIE_W, TIE_T, BEND = 4.8, 1.5, 3.8
SHANK, HEAD_D, HEAD_H = 9.525, 20., 10.
EPS_VOLUME = 1e-6


def load_part(name):
    path = OUT / 'STL' / (name + '.stl')
    tri = trimesh.load_mesh(path, process=True)
    if not (tri.is_volume and tri.body_count == 1):
        raise ValueError(f'Invalid mesh {name}')
    val = M(md.Mesh64(np.array(tri.vertices), np.array(tri.faces, dtype=np.uint64)))
    if val.status() != md.Error.NoError or len(val.decompose()) != 1:
        raise ValueError(f'Not a single manifold {name}')
    return val, dict(sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
                     size_mm=tri.extents.round(4).tolist(), volume_mm3=round(val.volume(), 4),
                     triangles=len(tri.faces))


def check_pairs(parts):
    largest = 0.
    for (name, a), (other, b) in combinations(parts.items(), 2):
        overlap = a ^ b
        volume = abs(overlap.volume())
        if overlap.status() != md.Error.NoError or not volume <= EPS_VOLUME:
            raise ValueError(f'{name} / {other} overlap {volume:g} mm^3')
        largest = max(largest, volume)
    return dict(pairs=math.comb(len(parts), 2), max_overlap_mm3=round(largest, 9))


def tie(y, z_bottom):
    # A closed strap envelope. Both runs splay slightly outward towards B
    # for the radiused return around each tunnel mouth. The ratchet head
    # goes on the open top between the two fairleads.
    x1, x2 = 31.95 - BEND, 33.60 - BEND
    z1, z2 = TIE_T/2 - BEND, z_bottom + BEND
    def boundary(offset):
        return C.batch_hull([C.circle(BEND + offset, 192).translate((sign*x, z))
                             for sign in (-1, 1) for x, z in ((x1, z1), (x2, z2))])
    section = boundary(TIE_T/2) - boundary(-TIE_T/2)
    body = M.extrude(section, TIE_W).rotate((90, 0, 0)).translate((0, y + TIE_W/2, 0))
    length = 2*(x1 + x2 + math.hypot(x1-x2, z1-z2)) + math.tau*BEND
    return body, length


def assembly(a, b, w, t):
    # Seat contacts at the actual extrema of the STL bearing areas to
    # accommodate the sub-micron deviations introduced by mesh simplification.
    face = (a ^ box(-w/2, -60, -15, w/2, 60, 1)).bounding_box()[2]
    top, bottom = face - PAD, face - PAD - t
    z_reel = bottom - PAD - b.bounding_box()[5]
    rear = shift(b, z=z_reel)
    arm = box(-w/2, -100, bottom, w/2, 100, top)
    pieces = dict(saddle=a, reel=rear, arm=arm,
                  pad_A=box(-20, -26, top, 20, 26, face),
                  pad_B_left=box(-22, -25, bottom-PAD, -16, 25, bottom),
                  pad_B_right=box(16, -25, bottom-PAD, 22, 25, bottom))
    bolt_seat = (a ^ cyl(HEAD_D/2, -15, 1, -REACH)).bounding_box()[2]
    shank = cyl(SHANK/2, bolt_seat, bolt_seat + LENGTH, -REACH, n=256)
    head = cyl(HEAD_D/2, bolt_seat - HEAD_H, bolt_seat, -REACH, n=192)
    # A clear straight approach to the bearing from below the assembly.
    approach = cyl(HEAD_D/2, -110, bolt_seat - HEAD_H, -REACH, n=192)
    pieces.update(shank=shank, head=head, approach=approach)
    gaps = []
    for y in (-TIE_Y, TIE_Y):
        band, length = tie(y, z_reel + TUBE_Z)
        pieces[f'tie_{y}'] = band
        # Exclude the intended flat-on-flat contact on the outer face of A.
        throat = band ^ box(-45, -32, -PLATE+.6, 45, 32, -1.55)
        gaps.append(dict(y_mm=y, saddle_throat_gap_mm=round(a.min_gap(throat, 3), 4),
                         reel_gap_mm=round(rear.min_gap(band, 3), 4)))
    result = check_pairs(pieces)
    lips = a ^ box(-42, -32, -25, 42, 32, -PLATE-.8)
    result.update(arm_mm=[w, t], lateral_lip_gap_each_mm=round(lips.min_gap(arm, 4), 4),
                  bolt_radial_gap_mm=round(shank.min_gap(a, 2), 4),
                  bolt_projection_mm=round(LENGTH+bolt_seat, 3),
                  tie_circuit_mm=round(length, 2), tie_remaining_of_300_mm=round(300-length, 2),
                  tie_gaps=gaps, overall_depth_without_locks_mm=round(-z_reel, 3))
    return result


def cable(b, diameter):
    # Conservative packing estimate. A complete stadium-shaped rectangular
    # sleeve bounds each circular wire. The first axial position in each
    # layer is left free for entry, exit and layer transition. No diagonal
    # packing or additional turns on the tapered portion are credited.
    d = diameter
    pitch_z, pitch_r = d+.2, d+.3
    slots, layers = math.floor((20.8-3.8-.3+.2)/pitch_z), 2
    radii = [CORE+.3+d/2+i*pitch_r for i in range(layers)]
    centers = [3.8+.3+d/2+k*pitch_z for k in range(1, slots)]
    parts = dict(reel=b)
    minimum = float('inf')
    for r, z in product(radii, centers):
        low, high = z-d/2, z+d/2
        # Circumscribe the outer circular ends despite polygon faceting.
        sleeve = (stadium3((r+d/2)/math.cos(math.pi/112), SPAN, low, high)
                  - stadium3(r-d/2, SPAN, low-1, high+1))
        parts[f'wrap_{r}_{z}'] = sleeve
        minimum = min(minimum, b.min_gap(sleeve, 3))
    slots_gap = []
    for sign in (-1, 1):
        end = cyl(d/2, -12, 4.1, sign*28, -sign*7)
        parts[f'end_{sign}'] = end
        slots_gap.append(round(b.min_gap(end, 2), 4))
    result = check_pairs(parts)
    per_turn = [4*SPAN + math.tau*r for r in radii]
    result.update(diameter_mm=d, layers=layers, turns_per_layer=len(centers),
                  full_turns=len(centers)*layers, reserved_lanes_per_layer=1,
                  layer_center_radii_mm=[round(r, 2) for r in radii],
                  axial_centers_from_outer_flange_mm=[round(z, 2) for z in centers],
                  lengths_per_turn_mm=[round(p, 1) for p in per_turn],
                  estimated_wound_length_excluding_leads_mm=round(sum(per_turn)*len(centers)),
                  sleeve_to_reel_gap_mm=round(minimum, 4),
                  parking_slot_radial_gaps_mm=slots_gap,
                  retention_margin_to_inner_flange_mm=round(FRONT-radii[-1]-d/2, 2))
    return result


def main():
    a, meta_a = load_part('A_Saddle')
    b, meta_b = load_part('B_Reel')
    a = a.rotate((180, 0, 0))
    cases = [(ARM_W, ARM_T), *product((44., 47.), (34., 38.))]
    results = [assembly(a, b, w, t) for w, t in cases]
    report = dict(
        status='PASS', stl={'A_Saddle':meta_a, 'B_Reel':meta_b}, max_permitted_overlap_mm3=EPS_VOLUME,
        assumptions=dict(
            arm='Centered rectangular prism, long axis Y. No side shims.',
            pad_A_mm=[40, 52, PAD], pad_B_each_mm=[6, 50, PAD], pad_B_centers_x_mm=[-19, 19],
            bolt_diameter_mm=SHANK, underhead_length_mm=LENGTH, bolt_head_envelope_mm=[HEAD_D, HEAD_H],
            tie_cross_section_mm=[TIE_W,TIE_T], centerline_bend_radius_mm=BEND,
            inner_bend_radius_mm=BEND-TIE_T/2, lateral_tie_centers_near_A_B_mm=[31.95,33.60],
            tie_length_mm=300, note='Lock and tail are excluded from the circuit. Place locks on the free face of A.'),
        fit=results, winding=[cable(b, d) for d in (4., 5.)],
        limits=[
            'Ideal STL geometry. No print tolerances, material creep, friction or load capacity are simulated.',
            'Check the real pivot, screen, microphone, cable access and the depth of the tapped insert before loading.',
            'Centered strap paths are feasible examples. Lock geometry, tension and the actual bend limit depend on the tie.',
            'Winding estimates use parallel turns, not continuous helical curves. Exits and transitions are not routed.',
            'Do not wind a cable whose specified minimum bend radius exceeds the available radius.'])
    (OUT / 'src' / 'validation.json').write_text(json.dumps(report, indent=2)+'\n')
    print(f"PASS: {len(results)} fits, {len(report['winding'])} cable sizes. See src/validation.json")


if __name__ == '__main__':
    main()
