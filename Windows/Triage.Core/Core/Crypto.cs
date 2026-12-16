using System.Security.Cryptography;
using System.Text;

namespace Triage;

/// The same primitives the iPhone uses through CryptoKit:
/// P-256 ECDH with raw 64-byte public keys (X‖Y), HKDF-SHA256, HMAC-SHA256 and ChaCha20-Poly1305 "combined" boxes
/// (12-byte nonce ‖ ciphertext ‖ 16-byte tag).
public sealed class EphemeralKey : IDisposable
{
    readonly ECDiffieHellman ec = ECDiffieHellman.Create(ECCurve.NamedCurves.nistP256);

    /// CryptoKit's rawRepresentation: X and Y, 32 bytes each.
    public byte[] PublicRaw
    {
        get
        {
            var p = ec.ExportParameters(false);
            return Pad(p.Q.X!).Concat(Pad(p.Q.Y!)).ToArray();
        }
    }

    static byte[] Pad(byte[] b) => b.Length == 32 ? b : new byte[32 - b.Length].Concat(b).ToArray();

    /// The X coordinate of the shared point (what CryptoKit's SharedSecret holds).
    public byte[] Shared(byte[] peerRaw)
    {
        if (peerRaw.Length != 64) throw new CryptographicException("Bad public key");
        var prm = new ECParameters
        {
            Curve = ECCurve.NamedCurves.nistP256,
            Q = new ECPoint { X = peerRaw[..32], Y = peerRaw[32..] },
        };
        using var peer = ECDiffieHellman.Create(prm);
        return ec.DeriveRawSecretAgreement(peer.PublicKey);
    }

    public void Dispose() => ec.Dispose();
}

public static class Crypto
{
    public static byte[] Random(int n) => RandomNumberGenerator.GetBytes(n);

    public static byte[] Hkdf(byte[] ikm, byte[] salt, string info, int length = 32) =>
        HKDF.DeriveKey(HashAlgorithmName.SHA256, ikm, length, salt, Encoding.UTF8.GetBytes(info));

    public static byte[] Hmac(byte[] key, byte[] data) => HMACSHA256.HashData(key, data);

    public static bool HmacValid(byte[] key, byte[] data, byte[] mac) =>
        CryptographicOperations.FixedTimeEquals(Hmac(key, data), mac);

    public static byte[] Sha256(byte[] data) => SHA256.HashData(data);

    public static byte[] Seal(byte[] key, ReadOnlySpan<byte> plain)
    {
        var nonce = Random(12);
        var ct = new byte[plain.Length];
        var tag = new byte[16];
        using (var c = new ChaCha20Poly1305(key)) c.Encrypt(nonce, plain, ct, tag);
        var o = new byte[12 + ct.Length + 16];
        nonce.CopyTo(o, 0);
        ct.CopyTo(o, 12);
        tag.CopyTo(o, 12 + ct.Length);
        return o;
    }

    public static byte[]? Open(byte[] key, ReadOnlySpan<byte> box)
    {
        if (box.Length < 28) return null;
        var plain = new byte[box.Length - 28];
        try
        {
            using var c = new ChaCha20Poly1305(key);
            c.Decrypt(box[..12], box[12..^16], box[^16..], plain);
            return plain;
        }
        catch (CryptographicException) { return null; }
    }

    public static byte[] Cat(params byte[][] parts)
    {
        var o = new byte[parts.Sum(p => p.Length)];
        var i = 0;
        foreach (var p in parts) { p.CopyTo(o, i); i += p.Length; }
        return o;
    }

    public static byte[] Utf8(string s) => Encoding.UTF8.GetBytes(s);
}
