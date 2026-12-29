// Task 14 | Salted, versioned password hashes. No plaintext storage or legacy fallback.
using System.Security.Cryptography;
using System.Text;
namespace Pluck.Api.Auth;

internal static class PasswordCodec
{
    private const int Iterations=600_000;
    private const string Prefix="pbkdf2-sha256";
    private static readonly byte[] DummySalt=RandomNumberGenerator.GetBytes(16);
    public static bool ValidNew(string? password) =>
        password is { Length: >=12 and <=128 } && !password.Any(char.IsControl);
    private static byte[] Derive(string password,byte[] salt) =>
        Rfc2898DeriveBytes.Pbkdf2(Encoding.UTF8.GetBytes(password),salt,Iterations,HashAlgorithmName.SHA256,32);
    public static string Encode(string password)
    {
        if (!ValidNew(password)) throw new ArgumentException("Invalid new password.");
        byte[] salt=RandomNumberGenerator.GetBytes(16);
        byte[] hash=Derive(password,salt);
        try { return $"{Prefix}${Iterations}${Convert.ToBase64String(salt)}${Convert.ToBase64String(hash)}"; }
        finally { CryptographicOperations.ZeroMemory(hash); }
    }
    public static bool Verify(string password,string? encoded)
    {
        if(password.Length>128) return false;
        byte[] salt=DummySalt,expected=new byte[32];
        bool supported=false;
        if(encoded is not null)
        {
            string[] p=encoded.Split('$');
            if(p.Length==4 && p[0]==Prefix && p[1]=="600000")
            {
                try
                {
                    byte[] decodedSalt=Convert.FromBase64String(p[2]),decodedHash=Convert.FromBase64String(p[3]);
                    if(decodedSalt.Length==16 && decodedHash.Length==32)
                    {salt=decodedSalt;expected=decodedHash;supported=true;}
                }
                catch(FormatException){}
            }
        }
        byte[] actual=Derive(password,salt);
        try { return CryptographicOperations.FixedTimeEquals(actual,expected) && supported; }
        finally { CryptographicOperations.ZeroMemory(actual);CryptographicOperations.ZeroMemory(expected); }
    }
}
