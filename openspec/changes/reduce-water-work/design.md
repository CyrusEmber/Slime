## Decisions

The host supplies camera and displacement bounds. The mesh owns patch selection and preserves the outer vertices. Culling must handle turning and zooming without rebuilding a large mesh on every change. The shallow solver owns activity and must account for propagation across tile borders. The underwater camera owns visibility of its transparent passes and must retain the existing optical order.

## Verification

Keep the existing 1080p capture, seed, lighting and simulation rates. Check shore, orbit, dive and return. Use the existing mean absolute RGB limit of 1/255 and at most 1% of pixels over 4/255 per channel. Measure each candidate with its own disabled control. Check coast run-up, river flow and the waterline before recommending defaults.
