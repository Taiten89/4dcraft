#version 460

layout (local_size_x=16, local_size_y=16, local_size_z=1) in;

layout(set = 0, binding = 0, std430)
restrict readonly buffer
Uniform_Struct
{
    int W, H;
    float a_blend, b_blend;
}
uniform_struct;
#define W uniform_struct.W
#define H uniform_struct.H
#define a_blend uniform_struct.a_blend
#define b_blend uniform_struct.b_blend

layout (rgba32f, set = 0, binding = 1) uniform image2D a;
layout (rgba32f, set = 0, binding = 2) uniform image2D b;

#define X int(gl_GlobalInvocationID.x)
#define Y int(gl_GlobalInvocationID.y)


void main () {
    if(X >= W || Y >= H)
        return;

    ivec2 XY = ivec2(X, Y);
    vec4 a_c = a_blend * imageLoad(a, XY);
    vec4 b_c = b_blend * imageLoad(b, XY);
    vec4 img_c = a_c + b_c;
    imageStore(a, XY, img_c);
}
