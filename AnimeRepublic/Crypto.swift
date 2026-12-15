import Foundation
import CommonCrypto
import CryptoKit
import JavaScriptCore

let API_UA = "Mozilla/5.0 (Linux; Android 15) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36"

enum Crypt {
    static let rsaNHex = "bdb1e04c2ec2e43729b1cec63c366d0f967da905e884e6f9743bf2b760319059cc3454ac4c5aefb30ff98e405010da311651c936e0ff9bcb22b4d593f1e08612db4eab0223aa14df2cbd3c692790787c0eb63d61e33b7839a1a9933279552d8c478c016c06ec77dfa2996181be1778b67c641294af31d166f05bb4a2458b52cb36f3a1aca6c5cf4394f4bbec321332fb71f7bda9f1364e5b008d988055ac958828f89ee543d224c4418b873a2abe39f3f56f822ce77aefc91140c8dee0bdfb7133d38c6a2a31a9d588cb570640e6c1ac5eac2566d85be351933ce97b8cf91498b29cff8bace433dfabb99834b1e8b4ab63052ea093d1f63f166f012bcab2791d"
    static let rsaDHex = "11b2607c7af84f961ddbaab0afb95c1f5228d2f5ec2549ef07baf7ffc7879831e86d116129966a3a48493dce1e2a1450f40619417768213ea8343aa09cb6178bf6cdb602731550f12919566370ff775e0b7950ecaae847650901eaeb908a33bf9c852134d4c886be644aeedfcdbe1ed2d773f68fcc70575ac51da912626e8700a8e68844ff3d4ea3e3c2d8e1a25d1b95a019b819672405d3e2d57c8aff99c83667049173750340e72f3aa548c052caa156cf792541c2972bd285a038cb2f49216b552acb3e58bf9603fed19e0bb8c366b2e67d2ac93973855da1d95d7879c9f90bada851933e625c43f43ea815a6ee0b1ad55142d9df6c590b90d332c630c279"

    static func md5(_ s: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(s.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func aesEncrypt(_ data: Data, key: Data, iv: Data) -> Data? {
        aes(data, key: key, iv: iv, decrypt: false)
    }

    static func aesDecrypt(_ data: Data, key: Data, iv: Data) -> Data? {
        aes(data, key: key, iv: iv, decrypt: true)
    }

    private static func aes(_ data: Data, key: Data, iv: Data, decrypt: Bool) -> Data? {
        guard !key.isEmpty, iv.count == kCCBlockSizeAES128 else { return nil }
        let outCap = data.count + kCCBlockSizeAES128
        var out = Data(count: outCap)
        var outLen = 0
        let status = out.withUnsafeMutableBytes { outBuf -> CCCryptorStatus in
            guard let outPtr = outBuf.baseAddress else { return -1 }
            return data.withUnsafeBytes { inBuf -> CCCryptorStatus in
                guard let inPtr = inBuf.baseAddress else { return -1 }
                return key.withUnsafeBytes { keyBuf -> CCCryptorStatus in
                    guard let keyPtr = keyBuf.baseAddress else { return -1 }
                    return iv.withUnsafeBytes { ivBuf -> CCCryptorStatus in
                        guard let ivPtr = ivBuf.baseAddress else { return -1 }
                        return CCCrypt(
                            decrypt ? CCOperation(kCCDecrypt) : CCOperation(kCCEncrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(kCCOptionPKCS7Padding),
                            keyPtr, key.count,
                            ivPtr,
                            inPtr, data.count,
                            outPtr, outCap,
                            &outLen
                        )
                    }
                }
            }
        }
        guard status == kCCSuccess, outLen > 0 || data.isEmpty else { return nil }
        return out.prefix(outLen)
    }

    static func base64Encode(_ data: Data) -> String {
        data.base64EncodedString()
    }

    static func hexToData(_ hex: String) -> Data {
        var data = Data()
        var chars = Array(hex)
        if chars.count % 2 == 1 { chars.insert("0", at: 0) }
        var i = 0
        while i + 1 < chars.count {
            let pair = String(chars[i...(i + 1)])
            if let b = UInt8(pair, radix: 16) { data.append(b) }
            i += 2
        }
        return data
    }

    /// RSA 裸模幂私钥解密，取会话密钥（与 Python 源逻辑一致：固定长度输出，跳过开头 2 字节后找 0 字节）。
    static func rsaSessionKey(_ base64Cipher: String) -> Data? {
        guard let cData = Data(base64Encoded: base64Cipher, options: .ignoreUnknownCharacters), !cData.isEmpty else { return nil }
        let cHex = cData.map { String(format: "%02x", $0) }.joined()
        guard let ctx = JSContext() else { return nil }
        ctx.exceptionHandler = { _, _ in }
        let script = """
        function animeModPow(hexB, hexE, hexM) {
          var b = BigInt('0x' + hexB);
          var e = BigInt('0x' + hexE);
          var m = BigInt('0x' + hexM);
          var r = 1n;
          b %= m;
          while (e > 0n) {
            if ((e & 1n) === 1n) { r = (r * b) % m; }
            b = (b * b) % m;
            e >>= 1n;
          }
          var h = r.toString(16);
          while (h.length < 512) { h = '0' + h; }
          return h;
        }
        """
        ctx.evaluateScript(script)
        let call = "animeModPow('\(cHex)','\(rsaDHex)','\(rsaNHex)')"
        guard let value = ctx.evaluateScript(call), !value.isUndefined, !value.isNull else { return nil }
        let hex = value.toString() ?? ""
        let raw = hexToData(hex)
        guard raw.count >= 20 else { return nil }
        var i = 2
        while i < raw.count && raw[i] != 0 { i += 1 }
        guard i + 17 <= raw.count else { return nil }
        return raw.subdata(in: (i + 1)..<(i + 17))
    }
}
