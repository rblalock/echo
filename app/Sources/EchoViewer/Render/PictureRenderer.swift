import CoreVideo
import Metal
import QuartzCore

/// Draws decoded pictures into a `CAMetalLayer` in one pass: pixel for pixel, nearest-neighbour, when the stream is
/// the drawable's size or within a pixel or two of it, and scaled smoothly otherwise.
///
/// Made on the main thread with its window's layer, then used only on the render queue.
public struct PictureRenderer: @unchecked Sendable {
  // Unchecked: after it is made, only the render queue uses it, and a CAMetalLayer's drawables may be taken there.

  // Rounding in an aspect-locked window leaves the stream up to this many pixels short of the drawable; it is drawn
  // centred at its own size rather than stretched by a fraction of a pixel.
  private static let slack = 2

  // Unchecked: the GPU reads these until the command buffer completes; they are only kept alive, never touched.
  private struct InUse: @unchecked Sendable {
    let picture: CVPixelBuffer
    let planes: [CVMetalTexture]
  }

  private let layer: CAMetalLayer
  private let queue: MTLCommandQueue
  private let pipeline: MTLRenderPipelineState
  private let textures: CVMetalTextureCache
  private let nearest: MTLSamplerState
  private let smooth: MTLSamplerState

  /// Creates a renderer for a layer; fails when Metal can't draw on this Mac.
  ///
  /// - Parameter layer: The layer, with its device and BGRA pixel format set.
  public init?(layer: CAMetalLayer) {
    guard let device = layer.device, let queue = device.makeCommandQueue(),
      let nearest = Self.sampler(device, .nearest), let smooth = Self.sampler(device, .linear)
    else {
      Log.picture.error("Metal isn't available")
      return nil
    }
    let library: MTLLibrary
    do {
      library = try device.makeLibrary(source: PictureShader.source, options: nil)
    } catch {
      Log.picture.error("The picture shader didn't compile: \(error.localizedDescription, privacy: .public)")
      return nil
    }
    let description = MTLRenderPipelineDescriptor()
    description.vertexFunction = library.makeFunction(name: "picture_vertex")
    description.fragmentFunction = library.makeFunction(name: "picture_fragment")
    description.colorAttachments[0].pixelFormat = layer.pixelFormat
    var textures: CVMetalTextureCache?
    // Unsafe: the cache is written through a pointer to a local that outlives the call.
    guard let pipeline = try? device.makeRenderPipelineState(descriptor: description),
      unsafe CVMetalTextureCacheCreate(nil, nil, device, nil, &textures) == kCVReturnSuccess,
      let textures
    else {
      Log.picture.error("The picture pipeline couldn't be made")
      return nil
    }
    self.layer = layer
    self.queue = queue
    self.pipeline = pipeline
    self.textures = textures
    self.nearest = nearest
    self.smooth = smooth
  }

  /// Draws a picture and calls `presented` with the host time it reached the screen. Only the last step, sending it to
  /// the screen, goes through `gate`, so whatever shuts the gate never waits on a drawable the layer holds back.
  ///
  /// - Parameters:
  ///   - picture: A decoded 4:4:4 picture.
  ///   - gate: Runs the step that sends the picture to the screen, or doesn't, and says whether it did.
  ///   - presented: Called once it is on screen, on no particular thread.
  /// - Returns: Whether it was drawn; when not, `presented` is never called.
  public func draw(
    _ picture: CVPixelBuffer,
    through gate: (_ present: () -> Void) -> Bool,
    presented: @escaping @Sendable (UInt64) -> Void
  ) -> Bool {
    guard let luma = texture(picture, plane: 0, format: .r8Unorm),
      let chroma = texture(picture, plane: 1, format: .rg8Unorm),
      let lumaTexture = CVMetalTextureGetTexture(luma),
      let chromaTexture = CVMetalTextureGetTexture(chroma),
      let drawable = layer.nextDrawable(),
      let commands = queue.makeCommandBuffer()
    else {
      return false
    }
    let target = drawable.texture
    let exact =
      abs(target.width - lumaTexture.width) <= Self.slack && abs(target.height - lumaTexture.height) <= Self.slack
    let area = Self.area(of: (lumaTexture.width, lumaTexture.height), in: (target.width, target.height), exact: exact)
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = target
    pass.colorAttachments[0].loadAction = area.fills ? .dontCare : .clear
    pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
    pass.colorAttachments[0].storeAction = .store
    guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else {
      return false
    }
    encoder.setViewport(
      MTLViewport(originX: area.x, originY: area.y, width: area.width, height: area.height, znear: 0, zfar: 1)
    )
    encoder.setRenderPipelineState(pipeline)
    encoder.setFragmentTexture(lumaTexture, index: 0)
    encoder.setFragmentTexture(chromaTexture, index: 1)
    encoder.setFragmentSamplerState(exact ? nearest : smooth, index: 0)
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    encoder.endEncoding()
    let inUse = InUse(picture: picture, planes: [luma, chroma])
    commands.addCompletedHandler { _ in
      withExtendedLifetime(inUse) {}
    }
    drawable.addPresentedHandler { drawable in
      let time = drawable.presentedTime > 0 ? drawable.presentedTime : CACurrentMediaTime()
      presented(UInt64(time * 1_000_000_000))
    }
    let drawn = gate {
      commands.present(drawable)
      commands.commit()
    }
    // The cache's housekeeping, which CoreVideo asks for periodically: textures of pools gone, as after a resize or a
    // display switch, are let go rather than kept.
    CVMetalTextureCacheFlush(textures, 0)
    return drawn
  }

  /// Where the picture goes in the drawable: centred at its own size when it is the drawable's within a pixel or two,
  /// else as large as fits in its own shape, with black bars where the shapes differ, as in full screen.
  ///
  /// - Parameters:
  ///   - picture: The picture's size in pixels.
  ///   - drawable: The drawable's size in pixels.
  ///   - exact: Whether the picture is drawn pixel for pixel.
  /// - Returns: The area, and whether it covers the whole drawable.
  static func area(
    of picture: (Int, Int),
    in drawable: (Int, Int),
    exact: Bool
  ) -> (x: Double, y: Double, width: Double, height: Double, fills: Bool) {
    let target = (Double(drawable.0), Double(drawable.1))
    let source = (Double(picture.0), Double(picture.1))
    guard source.0 > 0, source.1 > 0 else {
      return (0, 0, target.0, target.1, true)
    }
    let scale = exact ? 1 : min(target.0 / source.0, target.1 / source.1)
    let fitted = (source.0 * scale, source.1 * scale)
    let width = fitted.0.rounded()
    let height = fitted.1.rounded()
    let margin = ((target.0 - width) / 2, (target.1 - height) / 2)
    return (margin.0.rounded(.down), margin.1.rounded(.down), width, height, width >= target.0 && height >= target.1)
  }

  private func texture(_ picture: CVPixelBuffer, plane: Int, format: MTLPixelFormat) -> CVMetalTexture? {
    var texture: CVMetalTexture?
    // Unsafe: the texture is written through a pointer to a local that outlives the call.
    let status = unsafe CVMetalTextureCacheCreateTextureFromImage(
      nil,
      textures,
      picture,
      nil,
      format,
      CVPixelBufferGetWidthOfPlane(picture, plane),
      CVPixelBufferGetHeightOfPlane(picture, plane),
      plane,
      &texture
    )
    return status == kCVReturnSuccess ? texture : nil
  }

  private static func sampler(_ device: MTLDevice, _ filter: MTLSamplerMinMagFilter) -> MTLSamplerState? {
    let description = MTLSamplerDescriptor()
    description.minFilter = filter
    description.magFilter = filter
    return device.makeSamplerState(descriptor: description)
  }
}
