using System.Numerics;
using System.Security.Cryptography;

namespace Triage;

/// Pairing with a typed code, as a PAKE (CPace on X25519, Elligator 2 map). The 6-digit code never crosses the wire,
/// not even as a hash or a proof: someone in the middle gets one guess per try, never a way to test codes offline.
/// The same steps, byte for byte, are in the Mac, iPhone and Android apps; the smoke test checks the shared vectors.
public static class Cpace
{
    static readonly BigInteger P = BigInteger.Pow(2, 255) - 19;
    const int A = 486662;

    static BigInteger Mod(BigInteger x) { x %= P; return x.Sign < 0 ? x + P : x; }
    static BigInteger Le(ReadOnlySpan<byte> b) => new(b, isUnsigned: true, isBigEndian: false);
    static byte[] Enc(BigInteger x)
    {
        var o = new byte[32];
        Mod(x).TryWriteBytes(o, out _, isUnsigned: true, isBigEndian: false);
        return o;
    }

    /// Elligator 2 for Curve25519 (RFC 9380 §6.7.1, Z = 2): any field element to a point's u-coordinate.
    public static byte[] Map(BigInteger r)
    {
        var d = Mod(1 + 2 * r * r);
        var x1 = Mod(-A * BigInteger.ModPow(d, P - 2, P));
        if (x1.IsZero) x1 = Mod(-A);
        var gx1 = Mod(x1 * x1 * x1 + A * x1 * x1 + x1);
        var e = BigInteger.ModPow(gx1, (P - 1) / 2, P);
        return Enc(e.IsZero || e.IsOne ? x1 : Mod(-x1 - A));
    }

    /// The point both sides derive from the code and this connection.
    public static byte[] Generator(string code, byte[] sid)
    {
        var c = System.Text.Encoding.UTF8.GetBytes(code);
        var h = SHA512.HashData(Crypto.Cat(System.Text.Encoding.UTF8.GetBytes("Triage-CPace255"), new[] { (byte)c.Length }, c, sid));
        var r = Le(h.AsSpan(0, 32)) & (BigInteger.Pow(2, 255) - 1);
        return Map(Mod(r));
    }

    public static byte[]? X25519(byte[] k, byte[] u)
    {
        if (k.Length != 32 || u.Length != 32) return null;
        var o = new byte[32];
        Org.BouncyCastle.Math.EC.Rfc7748.X25519.ScalarMult(k, 0, u, 0, o, 0);
        return o.All(b => b == 0) ? null : o;     // a low-order point: refuse
    }

    public static byte[] Isk(byte[] sid, byte[] yPhone, byte[] yPc, byte[] k) =>
        Crypto.Sha256(Crypto.Cat(System.Text.Encoding.UTF8.GetBytes("Triage-CPace-ISK"), sid, yPhone, yPc, k));

    public static byte[] Tag(byte[] isk, string who) => Crypto.Hmac(isk, System.Text.Encoding.UTF8.GetBytes(who));

    /// One side of an exchange: a fresh scalar, and our share Y = y·G.
    public sealed class Side
    {
        readonly byte[] y = RandomNumberGenerator.GetBytes(32);
        public readonly byte[] Share;
        public Side(byte[] generator, byte[]? scalar = null)
        {
            if (scalar != null) y = scalar;
            Share = X25519(y, generator) ?? throw new CryptographicException("Bad generator");
        }
        public byte[]? Shared(byte[] peer) => X25519(y, peer);
    }
}
