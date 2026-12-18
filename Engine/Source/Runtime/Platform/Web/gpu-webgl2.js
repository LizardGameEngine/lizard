// The WebGL2 backend of the graphics driver: it makes what gpu-driver.js asks for and draws a
// pass. Every name, number and order it uses arrives in a command (Engine/Source/Runtime/Renderer/gpu/gpu.bend);
// what is fixed here is WebGL2's own way of doing each thing the commands name.
//
// Limits now:
// - Linked programs are kept for the life of the WebGL context, by their two texts, so a program
//   asked for again is not compiled again.
// - A lost context is not restored.

// GLSL's name of each uniform type a command may fill, and the WebGL2 call that fills it.
const TYPES = (gl) => new Map([
  [gl.FLOAT, ["float", (at, v) => gl.uniform1f(at, v[0])]],
  [gl.FLOAT_VEC2, ["vec2", (at, v) => gl.uniform2fv(at, v)]],
  [gl.FLOAT_VEC3, ["vec3", (at, v) => gl.uniform3fv(at, v)]],
  [gl.FLOAT_VEC4, ["vec4", (at, v) => gl.uniform4fv(at, v)]],
  [gl.FLOAT_MAT4, ["mat4", (at, v) => gl.uniformMatrix4fv(at, false, v)]],
  [gl.INT, ["int", (at, v) => gl.uniform1i(at, v[0])]],
  [gl.BOOL, ["bool", (at, v) => gl.uniform1i(at, v[0])]],
  [gl.UNSIGNED_INT, ["uint", (at, v) => gl.uniform1ui(at, v[0])]],
  [gl.SAMPLER_2D, ["sampler2D", null]],
]);

export function createBackend(canvas, { antialias }) {
  const gl = canvas.getContext("webgl2", { antialias });
  const types = TYPES(gl);
  const linked = new Map();   // the two texts of a program -> the program, or what the GPU said
  const meshes = new Map(), textures = new Map(), pipelines = new Map(), binds = new Map();
  let pass = null;

  function shader(type, text) {
    const s = gl.createShader(type);
    gl.shaderSource(s, text);
    gl.compileShader(s);
    if (gl.getShaderParameter(s, gl.COMPILE_STATUS)) return s;
    const message = gl.getShaderInfoLog(s);
    gl.deleteShader(s);
    throw new Error(message);
  }

  function link(vert, frag) {
    const program = gl.createProgram();
    const stages = [];
    try {
      stages.push(shader(gl.VERTEX_SHADER, vert), shader(gl.FRAGMENT_SHADER, frag));
      for (const stage of stages) gl.attachShader(program, stage);
      gl.linkProgram(program);
      if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program));
      const uniforms = new Map();
      for (let i = 0; i < gl.getProgramParameter(program, gl.ACTIVE_UNIFORMS); i++) {
        const { name, size, type } = gl.getActiveUniform(program, i);
        const [ty, set] = types.get(type) ?? ["", null];
        uniforms.set(name, { ty, size, set, at: gl.getUniformLocation(program, name) });
      }
      return { program, uniforms };
    } catch (error) {
      gl.deleteProgram(program);
      return { error: error.message };
    } finally {
      for (const stage of stages) gl.deleteShader(stage);
    }
  }

  function dropMesh(id) {
    const old = meshes.get(id);
    if (!old) return;
    gl.deleteVertexArray(old.vao);
    for (const buffer of old.buffers) gl.deleteBuffer(buffer);
    meshes.delete(id);
  }

  function dropTexture(id) {
    const old = textures.get(id);
    if (old) gl.deleteTexture(old.texture);
    textures.delete(id);
  }

  return {
    // Everything made by a command is dropped, but what has an id from `kept` on. Linked programs stay.
    reset(kept) {
      for (const id of [...meshes.keys()]) if (id < kept) dropMesh(id);
      for (const id of [...textures.keys()]) if (id < kept) dropTexture(id);
      for (const made of [pipelines, binds]) for (const id of [...made.keys()]) if (id < kept) made.delete(id);
      pass = null;
    },

    // A mesh: `vertices` is a typed array (null for a stream, filled every frame from the block's
    // `stream.floats` numbers at `stream.at`), `indices` a Uint32Array or null.
    mesh(id, stride, attrs, vertices, indices, stream) {
      dropMesh(id);
      const vao = gl.createVertexArray(), buffer = gl.createBuffer(), buffers = [buffer];
      gl.bindVertexArray(vao);
      gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
      if (vertices) gl.bufferData(gl.ARRAY_BUFFER, vertices, gl.STATIC_DRAW);
      for (const { location, size, num, offset } of attrs) {
        gl.enableVertexAttribArray(location);
        if (num === "AsShort") gl.vertexAttribIPointer(location, size, gl.UNSIGNED_SHORT, stride, offset);
        else gl.vertexAttribPointer(location, size, num === "AsUnit" ? gl.UNSIGNED_SHORT : gl.FLOAT, num === "AsUnit", stride, offset);
      }
      if (indices) {
        buffers.push(gl.createBuffer());
        gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, buffers[1]);
        gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, indices, gl.STATIC_DRAW);
      }
      gl.bindVertexArray(null);
      meshes.set(id, { vao, buffer, buffers, indexed: !!indices, stream });
    },

    // A picture, with its mipmaps.
    picture(id, image) {
      dropTexture(id);
      const texture = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, texture);
      gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, image);
      gl.generateMipmap(gl.TEXTURE_2D);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
      textures.set(id, { texture });
    },

    // w x h texels of four floats, the block's numbers at `at`. A frame fills the rows its two numbers
    // at `rows` say: the first, and how many.
    texels(id, w, h, at, rows) {
      dropTexture(id);
      const texture = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, texture);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, w, h, 0, gl.RGBA, gl.FLOAT, null);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
      textures.set(id, { texture, w, h, at, rows });
    },

    // w x h texels of one float, filled from the block's numbers at `at` in a frame whose number at
    // `fresh` is `mark`.
    single(id, w, h, at, fresh, mark) {
      dropTexture(id);
      const texture = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, texture);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.R32F, w, h, 0, gl.RED, gl.FLOAT, null);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
      textures.set(id, { texture, w, h, at, fresh, mark });
    },

    // A pipeline. Answers the uniforms the GPU kept ({ name, ty, size } each), or { error }.
    pipeline(id, vert, frag, lines, depth, over) {
      const key = vert + "\u0000" + frag;
      if (!linked.has(key)) linked.set(key, link(vert, frag));
      const made = linked.get(key);
      if (made.error !== undefined) { pipelines.delete(id); return { error: made.error }; }
      pipelines.set(id, { ...made, lines, depth, over });
      return { uniforms: [...made.uniforms].map(([name, { ty, size }]) => ({ name, ty, size })) };
    },

    bind(id, pipeline, entries) {
      binds.set(id, { pipeline, entries });
    },

    pass(r, g, b, draws) {
      pass = { r, g, b, draws };
    },

    // One picture: the pass's draws, with the frame's numbers. A draw is skipped while its `vis`
    // cell is 0, and while its mesh, its pipeline or its bind is not made.
    frame(block, vis) {
      if (!pass) return;
      gl.viewport(0, 0, canvas.width, canvas.height);
      gl.depthMask(true);   // clearing the depth buffer needs it writable
      gl.clearColor(pass.r, pass.g, pass.b, 1);
      gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      for (const tex of textures.values()) if (tex.mark !== undefined && block[tex.fresh] === tex.mark) {
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, tex.texture);
        gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, tex.w, tex.h, gl.RED, gl.FLOAT, block.subarray(tex.at, tex.at + tex.w * tex.h));
      }
      for (const tex of textures.values()) if (tex.rows !== undefined && block[tex.rows + 1] > 0) {
        const first = block[tex.rows], count = block[tex.rows + 1], row = tex.w * 4;
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, tex.texture);
        gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, first, tex.w, count, gl.RGBA, gl.FLOAT, block.subarray(tex.at + first * row, tex.at + (first + count) * row));
      }
      const filled = new Set();   // streams already filled in this frame
      for (const draw of pass.draws) {
        if (!vis[draw.vis]) continue;
        const mesh = meshes.get(draw.mesh), pipeline = pipelines.get(draw.pipeline), bound = binds.get(draw.bind);
        if (!mesh || !pipeline || !bound) continue;
        const { depth } = pipeline;
        gl.useProgram(pipeline.program);
        if (depth.test) gl.enable(gl.DEPTH_TEST); else gl.disable(gl.DEPTH_TEST);
        gl.depthMask(depth.write);
        if (depth.offset) { gl.enable(gl.POLYGON_OFFSET_FILL); gl.polygonOffset(depth.factor, depth.units); } else gl.disable(gl.POLYGON_OFFSET_FILL);
        if (pipeline.over) gl.enable(gl.BLEND); else gl.disable(gl.BLEND);
        for (const entry of bound.entries) {
          const uniform = pipeline.uniforms.get(entry.name);
          if (!uniform) continue;
          if (entry.$ === "Sampler") {
            const tex = textures.get(entry.texture);
            gl.activeTexture(gl.TEXTURE0 + entry.unit);
            gl.bindTexture(gl.TEXTURE_2D, tex ? tex.texture : null);
            gl.uniform1i(uniform.at, entry.unit);
          } else if (uniform.set) uniform.set(uniform.at, block.subarray(entry.at, entry.at + entry.count));
        }
        gl.bindVertexArray(mesh.vao);
        if (mesh.stream && !filled.has(mesh)) {
          filled.add(mesh);
          gl.bindBuffer(gl.ARRAY_BUFFER, mesh.buffer);
          gl.bufferData(gl.ARRAY_BUFFER, block.subarray(mesh.stream.at, mesh.stream.at + mesh.stream.floats), gl.DYNAMIC_DRAW);
        }
        const mode = pipeline.lines ? gl.LINES : gl.TRIANGLES;
        if (mesh.indexed) gl.drawElements(mode, draw.count, gl.UNSIGNED_INT, draw.first * Uint32Array.BYTES_PER_ELEMENT);
        else gl.drawArrays(mode, draw.first, draw.count);
      }
    },
  };
}
