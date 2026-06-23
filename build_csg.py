import math

rink_path = 'Scene/Rink.tscn'
with open(rink_path, 'r') as f:
    content = f.read()

boards_start = content.find('[node name="Boards"')
char_body_start = content.find('[node name="CharacterBody3D"')

if boards_start == -1 or char_body_start == -1:
    print("Could not find sections")
    exit(1)

# Extract the unique_id of Boards if present
boards_line = content[boards_start:content.find('\n', boards_start)]
import re
match = re.search(r'unique_id=(\d+)', boards_line)
unique_id_str = f' unique_id={match.group(1)}' if match else ''

collision_layer = "collision_layer = 3\ncollision_mask = 3\nuse_collision = true\n\n"

W_in = 14.398
L_in = 25.416
R_in = 14.398 * (28.0 / 85.0) # 4.743
T = 0.1

W_out = W_in + 2*T
L_out = L_in + 2*T
R_out = R_in + T

cx = W_in/2 - R_in
cz = L_in/2 - R_in

out = f'[node name="Boards" type="CSGCombiner3D" parent="Rink"{unique_id_str}]\n' + collision_layer

node_id = 101000

def add_csg_box(name, width, depth, height, op, y_offset=0.5):
    global node_id, out
    node_id += 1
    op_str = "operation = 2\n" if op == 2 else ""
    out += f'[node name="{name}" type="CSGBox3D" parent="Rink/Boards" unique_id={node_id}]\n'
    out += f'transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, {y_offset}, 0)\n'
    out += op_str
    out += f'size = Vector3({width:.5f}, {height:.5f}, {depth:.5f})\n'
    out += 'material = SubResource("StandardMaterial3D_board")\n\n'

def add_csg_cyl(name, radius, height, op, x, z, y_offset=0.5):
    global node_id, out
    node_id += 1
    op_str = "operation = 2\n" if op == 2 else ""
    out += f'[node name="{name}" type="CSGCylinder3D" parent="Rink/Boards" unique_id={node_id}]\n'
    out += f'transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {x:.5f}, {y_offset}, {z:.5f})\n'
    out += op_str
    out += f'radius = {radius:.5f}\n'
    out += f'height = {height:.5f}\n'
    out += 'sides = 64\n'
    out += 'smooth_faces = true\n'
    out += 'material = SubResource("StandardMaterial3D_board")\n\n'

# Outer solid
add_csg_box("OuterZ", W_out, L_out - 2*R_out, 1.0, 0)
add_csg_box("OuterX", W_out - 2*R_out, L_out, 1.0, 0)

add_csg_cyl("OuterTL", R_out, 1.0, 0, -cx, -cz)
add_csg_cyl("OuterTR", R_out, 1.0, 0, cx, -cz)
add_csg_cyl("OuterBL", R_out, 1.0, 0, -cx, cz)
add_csg_cyl("OuterBR", R_out, 1.0, 0, cx, cz)

# Inner hollow
# We make inner height slightly larger to prevent Z-fighting on top/bottom
add_csg_box("InnerZ", W_in, L_in - 2*R_in, 2.0, 2)
add_csg_box("InnerX", W_in - 2*R_in, L_in, 2.0, 2)

add_csg_cyl("InnerTL", R_in, 2.0, 2, -cx, -cz)
add_csg_cyl("InnerTR", R_in, 2.0, 2, cx, -cz)
add_csg_cyl("InnerBL", R_in, 2.0, 2, -cx, cz)
add_csg_cyl("InnerBR", R_in, 2.0, 2, cx, cz)

new_content = content[:boards_start] + out + content[char_body_start:]

with open(rink_path, 'w') as f:
    f.write(new_content)

print("CSG rink generated.")
