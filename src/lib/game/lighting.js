import * as THREE from "three";
import { glowTexture } from "./textures";

// Dusk sky: peach horizon into lavender, deepening to indigo overhead.
function buildSky(scene) {
  const sky = new THREE.Mesh(
    new THREE.SphereGeometry(460, 24, 16),
    new THREE.ShaderMaterial({
      uniforms: {
        topColor: { value: new THREE.Color("#3b3b6d") },
        midColor: { value: new THREE.Color("#8f7fc4") },
        bottomColor: { value: new THREE.Color("#f7d9c4") },
      },
      vertexShader: `
        varying vec3 vPos;
        void main() {
          vPos = position;
          gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
        }
      `,
      fragmentShader: `
        uniform vec3 topColor;
        uniform vec3 midColor;
        uniform vec3 bottomColor;
        varying vec3 vPos;
        void main() {
          float h = normalize(vPos).y * 0.5 + 0.5;
          vec3 low = mix(bottomColor, midColor, smoothstep(0.0, 0.55, h));
          vec3 sky = mix(low, topColor, smoothstep(0.45, 1.0, h));
          gl_FragColor = vec4(sky, 1.0);
        }
      `,
      side: THREE.BackSide,
      depthWrite: false,
    }),
  );
  scene.add(sky);
}

// Broad, bright light so the deck stays readable, with pastel bounce in the corners.
function buildLights(scene) {
  const hemi = new THREE.HemisphereLight(0xc9b8ff, 0xffe6d5, 1.18);
  scene.add(hemi);

  const sun = new THREE.DirectionalLight(0xffe8d2, 2.05);
  sun.position.set(58, 92, -46);
  sun.castShadow = true;
  sun.shadow.mapSize.set(1536, 1536);
  sun.shadow.camera.left = -62;
  sun.shadow.camera.right = 62;
  sun.shadow.camera.top = 62;
  sun.shadow.camera.bottom = -62;
  sun.shadow.camera.near = 1;
  sun.shadow.camera.far = 260;
  sun.shadow.bias = -0.0012;
  sun.shadow.normalBias = 0.03;
  scene.add(sun);

  const fill = new THREE.DirectionalLight(0xa8d8ff, 0.6);
  fill.position.set(-70, 50, 60);
  scene.add(fill);

  // sun bloom in the sky
  const sunGlow = new THREE.Sprite(
    new THREE.SpriteMaterial({
      map: glowTexture(),
      color: 0xffd9b8,
      transparent: true,
      depthWrite: false,
      fog: false,
      blending: THREE.AdditiveBlending,
    }),
  );
  sunGlow.position.copy(sun.position).multiplyScalar(2.8);
  sunGlow.scale.setScalar(210);
  scene.add(sunGlow);

  // coloured bounce around the arena
  [
    [-34, 9, -34, 0xff9ec4],
    [34, 9, -34, 0x9fd8ff],
    [-34, 9, 34, 0xc9b8ff],
    [34, 9, 34, 0xffc9a8],
  ].forEach(([x, y, z, color]) => {
    const light = new THREE.PointLight(color, 210, 78, 2);
    light.position.set(x, y, z);
    scene.add(light);
  });

  return sun;
}

export function buildSkyAndLights(scene) {
  buildSky(scene);
  return buildLights(scene);
}