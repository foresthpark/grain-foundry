/// Tetrahedral interpolation on an n×n×n grid. `point` is in grid units (0...n-1 per axis);
/// `node(r, g, b)` returns the value stored at an integer grid position.
@inline(__always)
func tetrahedral(_ point: SIMD3<Double>, gridPoints n: Int, node: (Int, Int, Int) -> SIMD3<Double>) -> SIMD3<Double> {
    let lower = SIMD3<Int>(point.rounded(.down)).clamped(lowerBound: .zero, upperBound: SIMD3(repeating: n - 2))
    let f = point - SIMD3<Double>(lower)
    let (r, g, b) = (lower.x, lower.y, lower.z)
    let c000 = node(r, g, b), c111 = node(r + 1, g + 1, b + 1)

    if f.x >= f.y {
        if f.y >= f.z {
            let c100 = node(r + 1, g, b), c110 = node(r + 1, g + 1, b)
            return c000 + f.x * (c100 - c000) + f.y * (c110 - c100) + f.z * (c111 - c110)
        }
        if f.x >= f.z {
            let c100 = node(r + 1, g, b), c101 = node(r + 1, g, b + 1)
            return c000 + f.x * (c100 - c000) + f.z * (c101 - c100) + f.y * (c111 - c101)
        }
        let c001 = node(r, g, b + 1), c101 = node(r + 1, g, b + 1)
        return c000 + f.z * (c001 - c000) + f.x * (c101 - c001) + f.y * (c111 - c101)
    }
    if f.x >= f.z {
        let c010 = node(r, g + 1, b), c110 = node(r + 1, g + 1, b)
        return c000 + f.y * (c010 - c000) + f.x * (c110 - c010) + f.z * (c111 - c110)
    }
    if f.y >= f.z {
        let c010 = node(r, g + 1, b), c011 = node(r, g + 1, b + 1)
        return c000 + f.y * (c010 - c000) + f.z * (c011 - c010) + f.x * (c111 - c011)
    }
    let c001 = node(r, g, b + 1), c011 = node(r, g + 1, b + 1)
    return c000 + f.z * (c001 - c000) + f.y * (c011 - c001) + f.x * (c111 - c011)
}

/// Trilinear interpolation, same conventions as `tetrahedral`. ColorSync renders mft2 CLUTs this way.
func trilinear(_ point: SIMD3<Double>, gridPoints n: Int, node: (Int, Int, Int) -> SIMD3<Double>) -> SIMD3<Double> {
    let lower = SIMD3<Int>(point.rounded(.down)).clamped(lowerBound: .zero, upperBound: SIMD3(repeating: n - 2))
    let f = point - SIMD3<Double>(lower)
    var sum = SIMD3<Double>.zero
    for dr in 0...1 {
        for dg in 0...1 {
            for db in 0...1 {
                let weight = (dr == 1 ? f.x : 1 - f.x) * (dg == 1 ? f.y : 1 - f.y) * (db == 1 ? f.z : 1 - f.z)
                sum += weight * node(lower.x + dr, lower.y + dg, lower.z + db)
            }
        }
    }
    return sum
}
