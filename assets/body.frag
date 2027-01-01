#version 320 es
#include <flutter/runtime_effect.glsl>

uniform vec2 center;
uniform float radius;
uniform float seed;
uniform float surface;
uniform vec3 base;
uniform float angle;
uniform float diagram;
uniform float ice;
uniform float latitude;
uniform float longitude;
uniform float perspectiveRatio;
uniform float activityPhase;
uniform float stellarDetail;
uniform float lavaExposure;
uniform float lavaPass;
uniform float atmosphere;
out vec4 frag_color;

#define bodyPixels radius
#include "surface.glsl"
#include "accretion.glsl"

void main() {
  vec2 xy = (FlutterFragCoord().xy-center)/radius;
  if (surface == kBlackHole) {
    frag_color = accretion(xy,angle,latitude,activityPhase,seed,radius,longitude);
    return;
  }
  float z = sqrt(max(0.0,1.0-dot(xy,xy)));
  // Intersect the viewing ray with the sphere. At close range the visible
  // cap ends before the equator. Rotate into the body's fixed 3D frame.
  float k = perspectiveRatio;
  vec3 normal = vec3(xy * sqrt(1.0-k*k),z+k)/(1.0+k*z);
  vec3 colour = surfaceColour(normal,z,1.0);
  if (atmosphere > 0.0 && lavaPass != 2.0) colour = airlight(colour,z,1.0,atmosphere);
  frag_color = vec4(colour,1.0);
}
