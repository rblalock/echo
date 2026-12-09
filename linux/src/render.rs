//! GPU YCbCr 4:4:4 -> RGB renderer using wgpu (Vulkan) with exact BT.709 math matching PictureShader.swift.

use crate::decode::DecodedPicture;
use crate::overlay::RasterizedPill;
use anyhow::{Context, Result};
use std::sync::Arc;
use wgpu::util::DeviceExt;
use winit::window::Window;

const OVERLAY_WGSL: &str = r#"
struct OverlayUniforms {
    rect_ndc: vec4<f32>, // x0, y0 (top-left NDC), x1, y1 (bottom-right NDC)
    opacity: f32,
    _pad0: f32,
    _pad1: f32,
    _pad2: f32,
};

@group(0) @binding(0) var tex_overlay: texture_2d<f32>;
@group(0) @binding(1) var samp: sampler;
@group(0) @binding(2) var<uniform> ou: OverlayUniforms;

struct OVsOut {
    @builtin(position) pos: vec4<f32>,
    @location(0) uv: vec2<f32>,
};

@vertex
fn ovs_main(@builtin(vertex_index) idx: u32) -> OVsOut {
    let x0 = ou.rect_ndc.x;
    let y0 = ou.rect_ndc.y;
    let x1 = ou.rect_ndc.z;
    let y1 = ou.rect_ndc.w;
    var pts = array<vec2<f32>, 6>(
        vec2<f32>(x0, y0),
        vec2<f32>(x1, y0),
        vec2<f32>(x0, y1),
        vec2<f32>(x1, y0),
        vec2<f32>(x1, y1),
        vec2<f32>(x0, y1),
    );
    var uvs = array<vec2<f32>, 6>(
        vec2<f32>(0.0, 0.0),
        vec2<f32>(1.0, 0.0),
        vec2<f32>(0.0, 1.0),
        vec2<f32>(1.0, 0.0),
        vec2<f32>(1.0, 1.0),
        vec2<f32>(0.0, 1.0),
    );
    var out: OVsOut;
    out.pos = vec4<f32>(pts[idx], 0.0, 1.0);
    out.uv = uvs[idx];
    return out;
}

@fragment
fn ofs_main(in: OVsOut) -> @location(0) vec4<f32> {
    let c = textureSample(tex_overlay, samp, in.uv);
    return vec4<f32>(c.rgb, c.a * ou.opacity);
}
"#;

const SHADER_WGSL: &str = r#"
struct Uniforms {
    rect_ndc: vec4<f32>, // x0, y0 (top-left NDC), x1, y1 (bottom-right NDC)
    full_range: u32,
    _pad0: u32,
    _pad1: u32,
    _pad2: u32,
};

@group(0) @binding(0) var tex_y: texture_2d<f32>;
@group(0) @binding(1) var tex_u: texture_2d<f32>;
@group(0) @binding(2) var tex_v: texture_2d<f32>;
@group(0) @binding(3) var samp: sampler;
@group(0) @binding(4) var<uniform> u: Uniforms;

struct VsOut {
    @builtin(position) pos: vec4<f32>,
    @location(0) uv: vec2<f32>,
};

@vertex
fn vs_main(@builtin(vertex_index) idx: u32) -> VsOut {
    let x0 = u.rect_ndc.x;
    let y0 = u.rect_ndc.y;
    let x1 = u.rect_ndc.z;
    let y1 = u.rect_ndc.w;
    var corners = array<vec2<f32>, 6>(
        vec2<f32>(x0, y0),
        vec2<f32>(x1, y0),
        vec2<f32>(x0, y1),
        vec2<f32>(x1, y0),
        vec2<f32>(x1, y1),
        vec2<f32>(x0, y1),
    );
    var uvs = array<vec2<f32>, 6>(
        vec2<f32>(0.0, 0.0),
        vec2<f32>(1.0, 0.0),
        vec2<f32>(0.0, 1.0),
        vec2<f32>(1.0, 0.0),
        vec2<f32>(1.0, 1.0),
        vec2<f32>(0.0, 1.0),
    );
    var out: VsOut;
    out.pos = vec4<f32>(corners[idx], 0.0, 1.0);
    out.uv = uvs[idx];
    return out;
}

@fragment
fn fs_main(in: VsOut) -> @location(0) vec4<f32> {
    let y_raw = textureSample(tex_y, samp, in.uv).r;
    let cb_raw = textureSample(tex_u, samp, in.uv).r;
    let cr_raw = textureSample(tex_v, samp, in.uv).r;

    var y: f32;
    var cb: f32;
    var cr: f32;

    if (u.full_range != 0u) {
        y = y_raw;
        cb = cb_raw - 128.0 / 255.0;
        cr = cr_raw - 128.0 / 255.0;
    } else {
        // Exact BT.709 video-range coefficients from Echo's PictureShader.swift
        y = (y_raw - 16.0 / 255.0) * (255.0 / 219.0);
        cb = (cb_raw - 128.0 / 255.0) * (255.0 / 224.0);
        cr = (cr_raw - 128.0 / 255.0) * (255.0 / 224.0);
    }

    let r = clamp(y + 1.5748 * cr, 0.0, 1.0);
    let g = clamp(y - 0.1873 * cb - 0.4681 * cr, 0.0, 1.0);
    let b = clamp(y + 1.8556 * cb, 0.0, 1.0);

    return vec4<f32>(r, g, b, 1.0);
}
"#;

#[repr(C)]
#[derive(Clone, Copy)]
struct Uniforms {
    rect_ndc: [f32; 4],
    full_range: u32,
    _pad: [u32; 3],
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ScaleMode {
    /// Fit the Mac display cleanly inside the window (1 stream pixel = 1 screen pixel).
    Fit,
    /// Native 1:1 Mac pixels (centered if smaller than window, smooth cursor pan if larger).
    Native1to1,
}

impl Uniforms {
    fn as_bytes(&self) -> &[u8] {
        unsafe {
            std::slice::from_raw_parts(
                (self as *const Self).cast::<u8>(),
                std::mem::size_of::<Self>(),
            )
        }
    }
}

#[repr(C)]
#[derive(Clone, Copy)]
struct OverlayUniforms {
    rect_ndc: [f32; 4],
    opacity: f32,
    _pad: [f32; 3],
}

impl OverlayUniforms {
    fn as_bytes(&self) -> &[u8] {
        unsafe {
            std::slice::from_raw_parts(
                (self as *const Self).cast::<u8>(),
                std::mem::size_of::<Self>(),
            )
        }
    }
}

/// Rect of the aspect-fitted picture inside the window surface (in physical pixels).
#[derive(Debug, Clone, Copy)]
pub struct PictureRect {
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
}

pub struct Renderer {
    surface: wgpu::Surface<'static>,
    device: wgpu::Device,
    queue: wgpu::Queue,
    config: wgpu::SurfaceConfiguration,
    pipeline: wgpu::RenderPipeline,
    bind_group_layout: wgpu::BindGroupLayout,
    sampler: wgpu::Sampler,
    uniform_buf: wgpu::Buffer,
    tex_y: Option<wgpu::Texture>,
    tex_u: Option<wgpu::Texture>,
    tex_v: Option<wgpu::Texture>,
    bind_group: Option<wgpu::BindGroup>,
    pic_size: (u32, u32),
    uv_size: (u32, u32),
    full_range: bool,
    scale_mode: ScaleMode,
    pan_norm: (f64, f64),
    overlay_pipeline: wgpu::RenderPipeline,
    overlay_bgl: wgpu::BindGroupLayout,
    overlay_uniform_buf: wgpu::Buffer,
    overlay_tex: Option<wgpu::Texture>,
    overlay_bg: Option<wgpu::BindGroup>,
    overlay_tex_size: (u32, u32),
    overlay_opacity: f32,
}

impl Renderer {
    pub fn new(window: Arc<Window>) -> Result<Self> {
        let size = window.inner_size();
        let width = size.width.max(1);
        let height = size.height.max(1);

        // Prefer pure Vulkan first (avoids initializing an unused Mesa EGL/Wayland display
        // context alongside Vulkan); fall back to GL only if no Vulkan adapter exists.
        let (surface, adapter) = {
            let vk_instance = wgpu::Instance::new(&wgpu::InstanceDescriptor {
                backends: wgpu::Backends::VULKAN,
                ..Default::default()
            });
            let vk_surface = vk_instance.create_surface(window.clone()).ok();
            let vk_adapter = vk_surface.as_ref().and_then(|s| {
                pollster::block_on(vk_instance.request_adapter(&wgpu::RequestAdapterOptions {
                    power_preference: wgpu::PowerPreference::HighPerformance,
                    compatible_surface: Some(s),
                    force_fallback_adapter: false,
                }))
            });
            if let (Some(surface), Some(adapter)) = (vk_surface, vk_adapter) {
                (surface, adapter)
            } else {
                let gl_instance = wgpu::Instance::new(&wgpu::InstanceDescriptor {
                    backends: wgpu::Backends::GL,
                    ..Default::default()
                });
                let surface = gl_instance
                    .create_surface(window)
                    .context("creating wgpu window surface")?;
                let adapter = pollster::block_on(gl_instance.request_adapter(
                    &wgpu::RequestAdapterOptions {
                        power_preference: wgpu::PowerPreference::HighPerformance,
                        compatible_surface: Some(&surface),
                        force_fallback_adapter: false,
                    },
                ))
                .context("no compatible GPU adapter found")?;
                (surface, adapter)
            }
        };

        let (device, queue) = pollster::block_on(adapter.request_device(
            &wgpu::DeviceDescriptor {
                label: Some("echo-device"),
                required_features: wgpu::Features::empty(),
                required_limits: wgpu::Limits::default(),
                memory_hints: wgpu::MemoryHints::Performance,
            },
            None,
        ))
        .context("requesting wgpu device")?;

        let caps = surface.get_capabilities(&adapter);
        // Prefer non-sRGB UNORM surface format so our already-gamma-encoded BT.709 RGB values
        // display identically to macOS Metal without double gamma conversion.
        let format = caps
            .formats
            .iter()
            .copied()
            .find(|f| !f.is_srgb())
            .unwrap_or(caps.formats[0]);

        // Lowest-latency presentation mode available: Mailbox (zero tear, latest frame wins)
        // -> Immediate -> Fifo.
        let present_mode = if caps.present_modes.contains(&wgpu::PresentMode::Mailbox) {
            wgpu::PresentMode::Mailbox
        } else if caps.present_modes.contains(&wgpu::PresentMode::Immediate) {
            wgpu::PresentMode::Immediate
        } else {
            wgpu::PresentMode::Fifo
        };

        let config = wgpu::SurfaceConfiguration {
            usage: wgpu::TextureUsages::RENDER_ATTACHMENT,
            format,
            width,
            height,
            present_mode,
            alpha_mode: caps.alpha_modes[0],
            view_formats: vec![],
            desired_maximum_frame_latency: 1,
        };
        surface.configure(&device, &config);

        let shader = device.create_shader_module(wgpu::ShaderModuleDescriptor {
            label: Some("echo-yuv444-shader"),
            source: wgpu::ShaderSource::Wgsl(SHADER_WGSL.into()),
        });

        let bind_group_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("echo-bgl"),
            entries: &[
                tex_entry(0),
                tex_entry(1),
                tex_entry(2),
                wgpu::BindGroupLayoutEntry {
                    binding: 3,
                    visibility: wgpu::ShaderStages::FRAGMENT,
                    ty: wgpu::BindingType::Sampler(wgpu::SamplerBindingType::Filtering),
                    count: None,
                },
                wgpu::BindGroupLayoutEntry {
                    binding: 4,
                    visibility: wgpu::ShaderStages::VERTEX_FRAGMENT,
                    ty: wgpu::BindingType::Buffer {
                        ty: wgpu::BufferBindingType::Uniform,
                        has_dynamic_offset: false,
                        min_binding_size: None,
                    },
                    count: None,
                },
            ],
        });

        let pipeline_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: Some("echo-pipeline-layout"),
            bind_group_layouts: &[&bind_group_layout],
            push_constant_ranges: &[],
        });

        let pipeline = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
            label: Some("echo-pipeline"),
            layout: Some(&pipeline_layout),
            vertex: wgpu::VertexState {
                module: &shader,
                entry_point: Some("vs_main"),
                buffers: &[],
                compilation_options: Default::default(),
            },
            fragment: Some(wgpu::FragmentState {
                module: &shader,
                entry_point: Some("fs_main"),
                targets: &[Some(wgpu::ColorTargetState {
                    format,
                    blend: None,
                    write_mask: wgpu::ColorWrites::ALL,
                })],
                compilation_options: Default::default(),
            }),
            primitive: wgpu::PrimitiveState::default(),
            depth_stencil: None,
            multisample: wgpu::MultisampleState::default(),
            multiview: None,
            cache: None,
        });

        let sampler = device.create_sampler(&wgpu::SamplerDescriptor {
            label: Some("echo-sampler"),
            mag_filter: wgpu::FilterMode::Linear,
            min_filter: wgpu::FilterMode::Linear,
            ..Default::default()
        });

        let initial_uniforms = Uniforms {
            rect_ndc: [-1.0, 1.0, 1.0, -1.0],
            full_range: 0,
            _pad: [0; 3],
        };
        let uniform_buf = device.create_buffer_init(&wgpu::util::BufferInitDescriptor {
            label: Some("echo-uniforms"),
            contents: initial_uniforms.as_bytes(),
            usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
        });

        let overlay_shader = device.create_shader_module(wgpu::ShaderModuleDescriptor {
            label: Some("echo-overlay-shader"),
            source: wgpu::ShaderSource::Wgsl(OVERLAY_WGSL.into()),
        });
        let overlay_bgl = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("echo-overlay-bgl"),
            entries: &[
                tex_entry(0),
                wgpu::BindGroupLayoutEntry {
                    binding: 1,
                    visibility: wgpu::ShaderStages::FRAGMENT,
                    ty: wgpu::BindingType::Sampler(wgpu::SamplerBindingType::Filtering),
                    count: None,
                },
                wgpu::BindGroupLayoutEntry {
                    binding: 2,
                    visibility: wgpu::ShaderStages::VERTEX_FRAGMENT,
                    ty: wgpu::BindingType::Buffer {
                        ty: wgpu::BufferBindingType::Uniform,
                        has_dynamic_offset: false,
                        min_binding_size: None,
                    },
                    count: None,
                },
            ],
        });
        let overlay_pl = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: Some("echo-overlay-pl"),
            bind_group_layouts: &[&overlay_bgl],
            push_constant_ranges: &[],
        });
        let overlay_pipeline = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
            label: Some("echo-overlay-pipeline"),
            layout: Some(&overlay_pl),
            vertex: wgpu::VertexState {
                module: &overlay_shader,
                entry_point: Some("ovs_main"),
                buffers: &[],
                compilation_options: Default::default(),
            },
            fragment: Some(wgpu::FragmentState {
                module: &overlay_shader,
                entry_point: Some("ofs_main"),
                targets: &[Some(wgpu::ColorTargetState {
                    format,
                    blend: Some(wgpu::BlendState::ALPHA_BLENDING),
                    write_mask: wgpu::ColorWrites::ALL,
                })],
                compilation_options: Default::default(),
            }),
            primitive: wgpu::PrimitiveState::default(),
            depth_stencil: None,
            multisample: wgpu::MultisampleState::default(),
            multiview: None,
            cache: None,
        });
        let overlay_uniform_buf = device.create_buffer_init(&wgpu::util::BufferInitDescriptor {
            label: Some("echo-overlay-uniforms"),
            contents: OverlayUniforms {
                rect_ndc: [0.0, 0.0, 0.0, 0.0],
                opacity: 0.0,
                _pad: [0.0; 3],
            }
            .as_bytes(),
            usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
        });

        Ok(Self {
            surface,
            device,
            queue,
            config,
            pipeline,
            bind_group_layout,
            sampler,
            uniform_buf,
            tex_y: None,
            tex_u: None,
            tex_v: None,
            bind_group: None,
            pic_size: (0, 0),
            uv_size: (0, 0),
            full_range: false,
            scale_mode: ScaleMode::Fit,
            pan_norm: (0.5, 0.5),
            overlay_pipeline,
            overlay_bgl,
            overlay_uniform_buf,
            overlay_tex: None,
            overlay_bg: None,
            overlay_tex_size: (0, 0),
            overlay_opacity: 0.0,
        })
    }

    pub fn resize(&mut self, width: u32, height: u32) {
        if width == 0 || height == 0 {
            return;
        }
        self.config.width = width;
        self.config.height = height;
        self.surface.configure(&self.device, &self.config);
        self.update_uniforms();
    }

    pub fn surface_size(&self) -> (u32, u32) {
        (self.config.width, self.config.height)
    }

    pub fn set_scale_mode(&mut self, mode: ScaleMode) {
        self.scale_mode = mode;
        self.update_uniforms();
    }

    /// Updates cursor-driven pan for `ScaleMode::Native1to1` when the native Mac frame is larger
    /// than the local window. Returns true if the viewport shifted and needs a redraw.
    pub fn update_pan_for_cursor(&mut self, cx: f64, cy: f64) -> bool {
        if self.scale_mode != ScaleMode::Native1to1 {
            return false;
        }
        let win_w = self.config.width.max(1) as f64;
        let win_h = self.config.height.max(1) as f64;
        let (pw, ph) = (self.pic_size.0 as f64, self.pic_size.1 as f64);
        if pw <= win_w && ph <= win_h {
            return false;
        }
        // Gentle 8% edge margin so every corner (Apple menu, Dock, menu bar) is easily reachable.
        let margin = 0.08;
        let nx = (((cx / win_w) - margin) / (1.0 - 2.0 * margin)).clamp(0.0, 1.0);
        let ny = (((cy / win_h) - margin) / (1.0 - 2.0 * margin)).clamp(0.0, 1.0);
        let changed = (nx - self.pan_norm.0).abs() > 0.0005 || (ny - self.pan_norm.1).abs() > 0.0005;
        self.pan_norm = (nx, ny);
        if changed {
            self.update_uniforms();
        }
        changed
    }

    pub fn picture_rect(&self) -> PictureRect {
        let win_w = self.config.width as f64;
        let win_h = self.config.height as f64;
        let (pw, ph) = self.pic_size;
        if pw == 0 || ph == 0 {
            return PictureRect {
                x: 0.0,
                y: 0.0,
                width: win_w,
                height: win_h,
            };
        }
        if self.scale_mode == ScaleMode::Native1to1 {
            let w = pw as f64;
            let h = ph as f64;
            let x = if w <= win_w {
                (win_w - w) * 0.5
            } else {
                -(w - win_w) * self.pan_norm.0
            };
            let y = if h <= win_h {
                (win_h - h) * 0.5
            } else {
                -(h - win_h) * self.pan_norm.1
            };
            return PictureRect {
                x,
                y,
                width: w,
                height: h,
            };
        }
        let pic_aspect = pw as f64 / ph as f64;
        let win_aspect = win_w / win_h;
        if win_aspect > pic_aspect {
            let h = win_h;
            let w = h * pic_aspect;
            PictureRect {
                x: (win_w - w) * 0.5,
                y: 0.0,
                width: w,
                height: h,
            }
        } else {
            let w = win_w;
            let h = w / pic_aspect;
            PictureRect {
                x: 0.0,
                y: (win_h - h) * 0.5,
                width: w,
                height: h,
            }
        }
    }

    pub fn upload_picture(&mut self, pic: &DecodedPicture) {
        let need_recreate = self.pic_size != (pic.width, pic.height)
            || self.uv_size != (pic.uv_width, pic.uv_height)
            || self.bind_group.is_none();

        if need_recreate {
            let ty = create_r8_texture(&self.device, "echo-y", pic.width, pic.height);
            let tu = create_r8_texture(&self.device, "echo-u", pic.uv_width, pic.uv_height);
            let tv = create_r8_texture(&self.device, "echo-v", pic.uv_width, pic.uv_height);

            let vy = ty.create_view(&Default::default());
            let vu = tu.create_view(&Default::default());
            let vv = tv.create_view(&Default::default());

            let bg = self.device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("echo-bg"),
                layout: &self.bind_group_layout,
                entries: &[
                    wgpu::BindGroupEntry {
                        binding: 0,
                        resource: wgpu::BindingResource::TextureView(&vy),
                    },
                    wgpu::BindGroupEntry {
                        binding: 1,
                        resource: wgpu::BindingResource::TextureView(&vu),
                    },
                    wgpu::BindGroupEntry {
                        binding: 2,
                        resource: wgpu::BindingResource::TextureView(&vv),
                    },
                    wgpu::BindGroupEntry {
                        binding: 3,
                        resource: wgpu::BindingResource::Sampler(&self.sampler),
                    },
                    wgpu::BindGroupEntry {
                        binding: 4,
                        resource: self.uniform_buf.as_entire_binding(),
                    },
                ],
            });

            self.tex_y = Some(ty);
            self.tex_u = Some(tu);
            self.tex_v = Some(tv);
            self.bind_group = Some(bg);
            self.pic_size = (pic.width, pic.height);
            self.uv_size = (pic.uv_width, pic.uv_height);
        }

        self.full_range = pic.full_range;
        self.update_uniforms();

        if let (Some(ty), Some(tu), Some(tv)) = (&self.tex_y, &self.tex_u, &self.tex_v) {
            upload_r8(&self.queue, ty, &pic.y, pic.width, pic.height);
            upload_r8(&self.queue, tu, &pic.u, pic.uv_width, pic.uv_height);
            upload_r8(&self.queue, tv, &pic.v, pic.uv_width, pic.uv_height);
        }
    }

    fn update_uniforms(&mut self) {
        let rect = self.picture_rect();
        let sw = self.config.width.max(1) as f32;
        let sh = self.config.height.max(1) as f32;
        let x0 = (rect.x as f32 / sw) * 2.0 - 1.0;
        let x1 = ((rect.x + rect.width) as f32 / sw) * 2.0 - 1.0;
        let y0 = 1.0 - (rect.y as f32 / sh) * 2.0;
        let y1 = 1.0 - ((rect.y + rect.height) as f32 / sh) * 2.0;
        let uniforms = Uniforms {
            rect_ndc: [x0, y0, x1, y1],
            full_range: u32::from(self.full_range),
            _pad: [0; 3],
        };
        self.queue
            .write_buffer(&self.uniform_buf, 0, uniforms.as_bytes());
    }

    pub fn upload_overlay(&mut self, pill: &RasterizedPill) {
        if pill.width == 0 || pill.height == 0 {
            return;
        }
        if self.overlay_tex_size != (pill.width, pill.height) || self.overlay_bg.is_none() {
            let tex = self.device.create_texture(&wgpu::TextureDescriptor {
                label: Some("echo-overlay-tex"),
                size: wgpu::Extent3d {
                    width: pill.width,
                    height: pill.height,
                    depth_or_array_layers: 1,
                },
                mip_level_count: 1,
                sample_count: 1,
                dimension: wgpu::TextureDimension::D2,
                format: wgpu::TextureFormat::Rgba8Unorm,
                usage: wgpu::TextureUsages::TEXTURE_BINDING | wgpu::TextureUsages::COPY_DST,
                view_formats: &[],
            });
            let view = tex.create_view(&Default::default());
            let bg = self.device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("echo-overlay-bg"),
                layout: &self.overlay_bgl,
                entries: &[
                    wgpu::BindGroupEntry {
                        binding: 0,
                        resource: wgpu::BindingResource::TextureView(&view),
                    },
                    wgpu::BindGroupEntry {
                        binding: 1,
                        resource: wgpu::BindingResource::Sampler(&self.sampler),
                    },
                    wgpu::BindGroupEntry {
                        binding: 2,
                        resource: self.overlay_uniform_buf.as_entire_binding(),
                    },
                ],
            });
            self.overlay_tex = Some(tex);
            self.overlay_bg = Some(bg);
            self.overlay_tex_size = (pill.width, pill.height);
        }
        if let Some(tex) = &self.overlay_tex {
            self.queue.write_texture(
                wgpu::TexelCopyTextureInfo {
                    texture: tex,
                    mip_level: 0,
                    origin: wgpu::Origin3d::ZERO,
                    aspect: wgpu::TextureAspect::All,
                },
                &pill.rgba,
                wgpu::TexelCopyBufferLayout {
                    offset: 0,
                    bytes_per_row: Some(pill.width * 4),
                    rows_per_image: Some(pill.height),
                },
                wgpu::Extent3d {
                    width: pill.width,
                    height: pill.height,
                    depth_or_array_layers: 1,
                },
            );
        }
    }

    pub fn set_overlay_layout(&mut self, x: f32, y: f32, w: u32, h: u32, opacity: f32) {
        self.overlay_opacity = opacity;
        if opacity <= 0.001 || w == 0 || h == 0 {
            return;
        }
        let sw = self.config.width.max(1) as f32;
        let sh = self.config.height.max(1) as f32;
        let x0 = (x / sw) * 2.0 - 1.0;
        let x1 = ((x + w as f32) / sw) * 2.0 - 1.0;
        let y0 = 1.0 - (y / sh) * 2.0;
        let y1 = 1.0 - ((y + h as f32) / sh) * 2.0;
        let u = OverlayUniforms {
            rect_ndc: [x0, y0, x1, y1],
            opacity,
            _pad: [0.0; 3],
        };
        self.queue
            .write_buffer(&self.overlay_uniform_buf, 0, u.as_bytes());
    }

    /// Draws a single full-window RGBA frame (used by the native Echo GUI launcher window).
    pub fn draw_fullscreen_rgba(&mut self, width: u32, height: u32, rgba: &[u8]) -> Result<()> {
        let pill = RasterizedPill {
            width,
            height,
            rgba: rgba.to_vec(),
        };
        self.upload_overlay(&pill);
        self.set_overlay_layout(0.0, 0.0, self.config.width, self.config.height, 1.0);
        self.draw()
    }

    pub fn draw(&mut self) -> Result<()> {
        let frame = match self.surface.get_current_texture() {
            Ok(f) => f,
            Err(wgpu::SurfaceError::Lost | wgpu::SurfaceError::Outdated) => {
                self.surface.configure(&self.device, &self.config);
                return Ok(());
            }
            Err(wgpu::SurfaceError::Timeout) => return Ok(()),
            Err(e) => return Err(e.into()),
        };

        let view = frame.texture.create_view(&Default::default());
        let mut encoder = self
            .device
            .create_command_encoder(&wgpu::CommandEncoderDescriptor {
                label: Some("echo-encoder"),
            });

        {
            let mut pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
                label: Some("echo-pass"),
                color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                    view: &view,
                    resolve_target: None,
                    ops: wgpu::Operations {
                        load: wgpu::LoadOp::Clear(wgpu::Color {
                            r: 0.04,
                            g: 0.04,
                            b: 0.05,
                            a: 1.0,
                        }),
                        store: wgpu::StoreOp::Store,
                    },
                })],
                depth_stencil_attachment: None,
                timestamp_writes: None,
                occlusion_query_set: None,
            });

            if let Some(bg) = &self.bind_group {
                pass.set_pipeline(&self.pipeline);
                pass.set_bind_group(0, bg, &[]);
                pass.draw(0..6, 0..1);
            }

            if self.overlay_opacity > 0.001
                && let Some(obg) = &self.overlay_bg
            {
                pass.set_pipeline(&self.overlay_pipeline);
                pass.set_bind_group(0, obg, &[]);
                pass.draw(0..6, 0..1);
            }
        }

        self.queue.submit(Some(encoder.finish()));
        frame.present();
        Ok(())
    }
}

fn tex_entry(binding: u32) -> wgpu::BindGroupLayoutEntry {
    wgpu::BindGroupLayoutEntry {
        binding,
        visibility: wgpu::ShaderStages::FRAGMENT,
        ty: wgpu::BindingType::Texture {
            sample_type: wgpu::TextureSampleType::Float { filterable: true },
            view_dimension: wgpu::TextureViewDimension::D2,
            multisampled: false,
        },
        count: None,
    }
}

fn create_r8_texture(device: &wgpu::Device, label: &str, width: u32, height: u32) -> wgpu::Texture {
    device.create_texture(&wgpu::TextureDescriptor {
        label: Some(label),
        size: wgpu::Extent3d {
            width,
            height,
            depth_or_array_layers: 1,
        },
        mip_level_count: 1,
        sample_count: 1,
        dimension: wgpu::TextureDimension::D2,
        format: wgpu::TextureFormat::R8Unorm,
        usage: wgpu::TextureUsages::TEXTURE_BINDING | wgpu::TextureUsages::COPY_DST,
        view_formats: &[],
    })
}

fn upload_r8(queue: &wgpu::Queue, tex: &wgpu::Texture, data: &[u8], width: u32, height: u32) {
    queue.write_texture(
        wgpu::TexelCopyTextureInfo {
            texture: tex,
            mip_level: 0,
            origin: wgpu::Origin3d::ZERO,
            aspect: wgpu::TextureAspect::All,
        },
        data,
        wgpu::TexelCopyBufferLayout {
            offset: 0,
            bytes_per_row: Some(width),
            rows_per_image: Some(height),
        },
        wgpu::Extent3d {
            width,
            height,
            depth_or_array_layers: 1,
        },
    );
}
