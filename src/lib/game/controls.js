// Keyboard and mouse binding for the arena. Installed onto the engine prototype.
const CONTROLS_KEY = "prism-strike-controls";
const DEFAULT_SETTINGS = { sensitivity: 1, invertY: false };
const MOVE_KEYS = ["KeyW", "KeyA", "KeyS", "KeyD", "ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight"];

export function readControls() {
  if (typeof window === "undefined") return { ...DEFAULT_SETTINGS };
  try {
    const raw = window.localStorage.getItem(CONTROLS_KEY);
    return raw ? { ...DEFAULT_SETTINGS, ...JSON.parse(raw) } : { ...DEFAULT_SETTINGS };
  } catch (error) {
    return { ...DEFAULT_SETTINGS };
  }
}

export function installControls(Engine) {
  Engine.prototype.bindEvents = function bindEvents() {
    this.onKeyDown = (e) => {
      if (!this.locked) return;
      this.keys.add(e.code);
      if (e.code === "Space" || e.code === "Tab" || MOVE_KEYS.includes(e.code)) e.preventDefault();
      if (e.code === "Tab") this.scoreboard = true;
      if (e.code === "KeyQ") this.useUltimate();
      if (e.code === "KeyE") this.useAbility();
      if (e.code === "KeyR") this.startReload(this.player);
      if (e.code === "KeyF") this.melee();
    };
    this.onKeyUp = (e) => {
      this.keys.delete(e.code);
      if (e.code === "Tab") this.scoreboard = false;
    };
    this.onMouseDown = (e) => {
      if (!this.locked) return;
      if (e.button === 0) this.firing = true;
      if (e.button === 1) this.melee();
      if (e.button === 2) this.aiming = true;
    };
    this.onMouseUp = (e) => {
      if (e.button === 0) this.firing = false;
      if (e.button === 2) this.aiming = false;
    };
    this.onMouseMove = (e) => {
      if (!this.locked) return;
      const sense = 0.0022 * (this.settings.sensitivity || 1);
      const invert = this.settings.invertY ? -1 : 1;
      this.yaw -= e.movementX * sense;
      this.pitch = Math.max(-1.4, Math.min(1.4, this.pitch - e.movementY * sense * invert));
    };
    this.onLockChange = () => {
      this.locked = document.pointerLockElement === this.canvas;
      this.paused = !this.locked && !this.ended;
      if (!this.locked) {
        this.firing = false;
        this.aiming = false;
        this.scoreboard = false;
        this.keys.clear();
      }
      this.pushHud();
    };
    this.onContext = (e) => e.preventDefault();
    this.onResize = () => this.resize();

    window.addEventListener("keydown", this.onKeyDown);
    window.addEventListener("keyup", this.onKeyUp);
    window.addEventListener("mousedown", this.onMouseDown);
    window.addEventListener("mouseup", this.onMouseUp);
    document.addEventListener("mousemove", this.onMouseMove);
    document.addEventListener("pointerlockchange", this.onLockChange);
    this.canvas.addEventListener("contextmenu", this.onContext);
    window.addEventListener("resize", this.onResize);
    if (typeof ResizeObserver !== "undefined") {
      this.ro = new ResizeObserver(() => this.resize());
      this.ro.observe(this.canvas.parentElement || this.canvas);
    }
  };

  Engine.prototype.requestLock = function requestLock() {
    if (!this.canvas?.requestPointerLock) return;
    const request = this.canvas.requestPointerLock();
    if (request && typeof request.catch === "function") request.catch(() => {});
  };

  Engine.prototype.updateSettings = function updateSettings(patch) {
    this.settings = { ...this.settings, ...patch };
    if (typeof window !== "undefined") {
      try {
        window.localStorage.setItem(CONTROLS_KEY, JSON.stringify(this.settings));
      } catch (error) {
        /* storage unavailable */
      }
    }
    this.pushHud();
  };
}