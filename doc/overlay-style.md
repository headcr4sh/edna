# Helmet overlay style

Use `OverlayPanel` for boxed content in the helmet HUD. The on-foot Role Panel
in Frontier Developments' *Elite Dangerous* is the visual reference.

- **Surface.** Use near-black glass with a subtle cyan tint at the edges and
  a target opacity of 75%. The scene behind the panel stays visible.
- **Frame.** Use a thin cyan rim with a shallow curve along the top and bottom.
  Draw short, brighter marks at all four corners.
- **Heading.** Use off-white Aldrich in uppercase, aligned left and separated
  from the content by a fine cyan rule. A map-only panel can fill the glass.
- **Content.** Use Sintony for readable text, with off-white for values and
  muted blue-grey for secondary labels. Use cyan for helmet symbology and
  reserve amber for content that needs emphasis.
- **Placement.** Leave a 2 px gap between anchored panels and the viewport edge.
  Let `GuiFocus` control when panels appear and keep content readable against
  changing scenery.
