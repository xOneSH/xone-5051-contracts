// Wave 13 pure-Go (standard library only) live client for xOne 5051.
//
// Reads the recorded Wave 13 manifest from ../../deployments/wave13.json (relative to this
// folder) or from the path given as the first argument. The RPC URL can be overridden with
// the XONE_5051_RPC environment variable.
//
// The signing key is read only from the XONE_5051_PRIVATE_KEY environment variable. When it is
// not set, the client runs read-only: it checks the recorded Go write transaction receipt and
// its Incremented log instead of sending a new transaction, and still calls precompile 0x0113.
// Results are printed as JSON to stdout.
package main

import (
	"bytes"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"math/big"
	"math/bits"
	"net/http"
	"os"
	"strconv"
	"strings"
	"time"
)

var rpcURL = defaultRPC()

func defaultRPC() string {
	if v := strings.TrimSpace(os.Getenv("XONE_5051_RPC")); v != "" {
		return v
	}
	return "https://rpc.xone.sh/5051"
}

const (
	userAgent = "xone-wave13-go-client/1.0"
	chainID   = 5051
)

// ---------- Minimal Keccak-256 (Ethereum 0x01 pad) ----------
var keccakRC = [24]uint64{
	0x0000000000000001, 0x0000000000008082, 0x800000000000808a, 0x8000000080008000,
	0x000000000000808b, 0x0000000080000001, 0x8000000080008081, 0x8000000000008009,
	0x000000000000008a, 0x0000000000000088, 0x0000000080008009, 0x000000008000000a,
	0x000000008000808b, 0x800000000000008b, 0x8000000000008089, 0x8000000000008003,
	0x8000000000008002, 0x8000000000000080, 0x000000000000800a, 0x800000008000000a,
	0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008,
}

var keccakRot = [24]int{
	1, 3, 6, 10, 15, 21, 28, 36, 45, 55, 2, 14,
	27, 41, 56, 8, 25, 43, 62, 18, 39, 61, 20, 44,
}

var keccakPi = [24]int{
	10, 7, 11, 17, 18, 3, 5, 16, 8, 21, 24, 4,
	15, 23, 19, 13, 12, 2, 20, 14, 22, 9, 6, 1,
}

func keccakF1600(st *[25]uint64) {
	var bc [5]uint64
	for r := 0; r < 24; r++ {
		for i := 0; i < 5; i++ {
			bc[i] = st[i] ^ st[i+5] ^ st[i+10] ^ st[i+15] ^ st[i+20]
		}
		for i := 0; i < 5; i++ {
			t := bc[(i+4)%5] ^ bits.RotateLeft64(bc[(i+1)%5], 1)
			for j := 0; j < 25; j += 5 {
				st[j+i] ^= t
			}
		}
		t := st[1]
		for i := 0; i < 24; i++ {
			j := keccakPi[i]
			bc[0] = st[j]
			st[j] = bits.RotateLeft64(t, keccakRot[i])
			t = bc[0]
		}
		for j := 0; j < 25; j += 5 {
			for i := 0; i < 5; i++ {
				bc[i] = st[j+i]
			}
			for i := 0; i < 5; i++ {
				st[j+i] ^= (^bc[(i+1)%5]) & bc[(i+2)%5]
			}
		}
		st[0] ^= keccakRC[r]
	}
}

func keccak256(data []byte) [32]byte {
	const rate = 136
	var st [25]uint64
	buf := make([]byte, len(data))
	copy(buf, data)
	for len(buf) >= rate {
		for i := 0; i < rate/8; i++ {
			st[i] ^= binary.LittleEndian.Uint64(buf[i*8 : (i+1)*8])
		}
		keccakF1600(&st)
		buf = buf[rate:]
	}
	var pad [rate]byte
	copy(pad[:], buf)
	pad[len(buf)] = 0x01
	pad[rate-1] |= 0x80
	for i := 0; i < rate/8; i++ {
		st[i] ^= binary.LittleEndian.Uint64(pad[i*8 : (i+1)*8])
	}
	keccakF1600(&st)
	var out [32]byte
	for i := 0; i < 4; i++ {
		binary.LittleEndian.PutUint64(out[i*8:(i+1)*8], st[i])
	}
	return out
}

// ---------- Pure-Go secp256k1 + RFC 6979 ECDSA ----------
var (
	secpP, _  = new(big.Int).SetString("FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFC2F", 16)
	secpN, _  = new(big.Int).SetString("FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141", 16)
	secpHalfN = new(big.Int).Rsh(secpN, 1)
	secpGx, _ = new(big.Int).SetString("79BE667EF9DCBBAC55A06295CE870B07029BFCDB2DCE28D959F2815B16F81798", 16)
	secpGy, _ = new(big.Int).SetString("483ADA7726A3C4655DA4FBFC0E1108A8FD17B448A68554199C47D08FFB10D4B8", 16)
	bigZero   = big.NewInt(0)
	bigTwo    = big.NewInt(2)
	bigThree  = big.NewInt(3)
)

func ecAdd(x1, y1, x2, y2 *big.Int) (*big.Int, *big.Int) {
	if x1 == nil || y1 == nil {
		return x2, y2
	}
	if x2 == nil || y2 == nil {
		return x1, y1
	}
	if x1.Cmp(x2) == 0 {
		if y1.Cmp(y2) != 0 {
			return nil, nil
		}
		return ecDouble(x1, y1)
	}
	num := new(big.Int).Sub(y2, y1)
	den := new(big.Int).Sub(x2, x1)
	den.Mod(den, secpP)
	inv := new(big.Int).ModInverse(den, secpP)
	lam := new(big.Int).Mul(num, inv)
	lam.Mod(lam, secpP)
	x3 := new(big.Int).Mul(lam, lam)
	x3.Sub(x3, x1).Sub(x3, x2).Mod(x3, secpP)
	y3 := new(big.Int).Sub(x1, x3)
	y3.Mul(y3, lam).Sub(y3, y1).Mod(y3, secpP)
	return x3, y3
}

func ecDouble(x1, y1 *big.Int) (*big.Int, *big.Int) {
	if x1 == nil || y1 == nil || y1.Sign() == 0 {
		return nil, nil
	}
	num := new(big.Int).Mul(bigThree, new(big.Int).Mul(x1, x1))
	den := new(big.Int).Mul(bigTwo, y1)
	den.Mod(den, secpP)
	inv := new(big.Int).ModInverse(den, secpP)
	lam := new(big.Int).Mul(num, inv)
	lam.Mod(lam, secpP)
	x3 := new(big.Int).Mul(lam, lam)
	x3.Sub(x3, new(big.Int).Mul(bigTwo, x1)).Mod(x3, secpP)
	y3 := new(big.Int).Sub(x1, x3)
	y3.Mul(y3, lam).Sub(y3, y1).Mod(y3, secpP)
	return x3, y3
}

func ecScalarMult(k *big.Int) (*big.Int, *big.Int) {
	var rx, ry *big.Int
	qx, qy := new(big.Int).Set(secpGx), new(big.Int).Set(secpGy)
	for i := 0; i < k.BitLen(); i++ {
		if k.Bit(i) == 1 {
			rx, ry = ecAdd(rx, ry, qx, qy)
		}
		qx, qy = ecDouble(qx, qy)
	}
	return rx, ry
}

func pad32(b []byte) []byte {
	out := make([]byte, 32)
	if len(b) >= 32 {
		copy(out, b[len(b)-32:])
	} else {
		copy(out[32-len(b):], b)
	}
	return out
}

func rfc6979K(priv *big.Int, hash [32]byte) *big.Int {
	x := pad32(priv.Bytes())
	h1 := hash[:]
	v := bytes.Repeat([]byte{0x01}, 32)
	k := bytes.Repeat([]byte{0x00}, 32)
	hmacFn := func(key []byte, parts ...[]byte) []byte {
		m := hmac.New(sha256.New, key)
		for _, p := range parts {
			m.Write(p)
		}
		return m.Sum(nil)
	}
	k = hmacFn(k, v, []byte{0x00}, x, h1)
	v = hmacFn(k, v)
	k = hmacFn(k, v, []byte{0x01}, x, h1)
	v = hmacFn(k, v)
	for {
		v = hmacFn(k, v)
		cand := new(big.Int).SetBytes(v)
		if cand.Sign() > 0 && cand.Cmp(secpN) < 0 {
			return cand
		}
		k = hmacFn(k, v, []byte{0x00})
		v = hmacFn(k, v)
	}
}

func signSecp256k1(priv *big.Int, hash [32]byte) (r, s *big.Int, recID uint64) {
	z := new(big.Int).SetBytes(hash[:])
	k := rfc6979K(priv, hash)
	rx, ry := ecScalarMult(k)
	r = new(big.Int).Mod(rx, secpN)
	recID = uint64(ry.Bit(0))
	if rx.Cmp(secpN) >= 0 {
		recID |= 2
	}
	kInv := new(big.Int).ModInverse(k, secpN)
	s = new(big.Int).Mul(r, priv)
	s.Add(s, z)
	s.Mul(s, kInv)
	s.Mod(s, secpN)
	if s.Cmp(secpHalfN) > 0 {
		s.Sub(secpN, s)
		recID ^= 1
	}
	return r, s, recID
}

// ---------- Minimal RLP Encoder ----------
func bigIntBytes(n *big.Int) []byte {
	if n == nil || n.Sign() == 0 {
		return []byte{}
	}
	return n.Bytes()
}

func rlpBytes(b []byte) []byte {
	if len(b) == 1 && b[0] < 0x80 {
		return b
	}
	if len(b) <= 55 {
		return append([]byte{byte(0x80 + len(b))}, b...)
	}
	lb := bigIntBytes(big.NewInt(int64(len(b))))
	out := append([]byte{byte(0xb7 + len(lb))}, lb...)
	return append(out, b...)
}

func rlpList(items ...[]byte) []byte {
	var body []byte
	for _, it := range items {
		body = append(body, it...)
	}
	if len(body) <= 55 {
		return append([]byte{byte(0xc0 + len(body))}, body...)
	}
	lb := bigIntBytes(big.NewInt(int64(len(body))))
	out := append([]byte{byte(0xf7 + len(lb))}, lb...)
	return append(out, body...)
}

func signEIP155Tx(priv *big.Int, nonce uint64, gasPrice *big.Int, gasLimit uint64, to []byte, value *big.Int, data []byte, cid uint64) []byte {
	unsigned := rlpList(
		rlpBytes(bigIntBytes(new(big.Int).SetUint64(nonce))),
		rlpBytes(bigIntBytes(gasPrice)),
		rlpBytes(bigIntBytes(new(big.Int).SetUint64(gasLimit))),
		rlpBytes(to),
		rlpBytes(bigIntBytes(value)),
		rlpBytes(data),
		rlpBytes(bigIntBytes(new(big.Int).SetUint64(cid))),
		rlpBytes([]byte{}),
		rlpBytes([]byte{}),
	)
	h := keccak256(unsigned)
	r, s, recID := signSecp256k1(priv, h)
	v := cid*2 + 35 + recID
	return rlpList(
		rlpBytes(bigIntBytes(new(big.Int).SetUint64(nonce))),
		rlpBytes(bigIntBytes(gasPrice)),
		rlpBytes(bigIntBytes(new(big.Int).SetUint64(gasLimit))),
		rlpBytes(to),
		rlpBytes(bigIntBytes(value)),
		rlpBytes(data),
		rlpBytes(bigIntBytes(new(big.Int).SetUint64(v))),
		rlpBytes(bigIntBytes(r)),
		rlpBytes(bigIntBytes(s)),
	)
}

// ---------- JSON-RPC Client ----------
type rpcResp struct {
	JSONRPC string          `json:"jsonrpc"`
	ID      int             `json:"id"`
	Result  json.RawMessage `json:"result"`
	Error   *struct {
		Code    int    `json:"code"`
		Message string `json:"message"`
	} `json:"error"`
}

var httpClient = &http.Client{Timeout: 30 * time.Second}

func rpcCall(method string, params any) (json.RawMessage, error) {
	body, _ := json.Marshal(map[string]any{
		"jsonrpc": "2.0",
		"id":      1,
		"method":  method,
		"params":  params,
	})
	req, err := http.NewRequest("POST", rpcURL, bytes.NewReader(body))
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("User-Agent", userAgent)
	resp, err := httpClient.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	raw, _ := io.ReadAll(resp.Body)
	var out rpcResp
	if err := json.Unmarshal(raw, &out); err != nil {
		return nil, fmt.Errorf("decode %s: %w (%s)", method, err, string(raw))
	}
	if out.Error != nil {
		return nil, fmt.Errorf("RPC %s error %d: %s", method, out.Error.Code, out.Error.Message)
	}
	return out.Result, nil
}

func rpcString(method string, params any) (string, error) {
	raw, err := rpcCall(method, params)
	if err != nil {
		return "", err
	}
	var s string
	if err := json.Unmarshal(raw, &s); err != nil {
		return "", err
	}
	return s, nil
}

func ethCallU256(to, dataHex string) (*big.Int, error) {
	res, err := rpcString("eth_call", []any{map[string]string{"to": to, "data": dataHex}, "latest"})
	if err != nil {
		return nil, err
	}
	b, _ := hex.DecodeString(strings.TrimPrefix(res, "0x"))
	if len(b) < 32 {
		return nil, fmt.Errorf("short eth_call result: %s", res)
	}
	return new(big.Int).SetBytes(b[:32]), nil
}

func ethCallAddr(to, dataHex string) (string, error) {
	res, err := rpcString("eth_call", []any{map[string]string{"to": to, "data": dataHex}, "latest"})
	if err != nil {
		return "", err
	}
	b, _ := hex.DecodeString(strings.TrimPrefix(res, "0x"))
	if len(b) < 32 {
		return "", fmt.Errorf("short eth_call addr: %s", res)
	}
	return "0x" + hex.EncodeToString(b[12:32]), nil
}

func selector(sig string) string {
	h := keccak256([]byte(sig))
	return "0x" + hex.EncodeToString(h[:4])
}

func mustHex(s string) []byte {
	s = strings.TrimPrefix(s, "0x")
	if len(s)%2 == 1 {
		s = "0" + s
	}
	b, err := hex.DecodeString(s)
	if err != nil {
		panic(err)
	}
	return b
}

func parseHexU64(s string) uint64 {
	v, err := strconv.ParseUint(strings.TrimPrefix(s, "0x"), 16, 64)
	if err != nil {
		panic(err)
	}
	return v
}

func main() {
	manifestPath := ""
	for _, p := range []string{"../../deployments/wave13.json", "deployments/wave13.json"} {
		if _, err := os.Stat(p); err == nil {
			manifestPath = p
			break
		}
	}
	if len(os.Args) > 1 {
		manifestPath = os.Args[1]
	}
	if manifestPath == "" {
		panic("deployments/wave13.json not found: run from tools/go-client-5051 or pass the manifest path")
	}
	manifestBytes, err := os.ReadFile(manifestPath)
	if err != nil {
		panic(err)
	}
	var manifest struct {
		RunRecord json.RawMessage `json:"runRecord"`
	}
	if err := json.Unmarshal(manifestBytes, &manifest); err != nil {
		panic(err)
	}
	w13Bytes := []byte(manifest.RunRecord)
	if len(w13Bytes) == 0 {
		panic("manifest has no runRecord")
	}
	var w13 struct {
		Accounts  map[string]string `json:"accounts"`
		Contracts map[string]struct {
			Address string `json:"address"`
		} `json:"contracts"`
		Tracks struct {
			Track5 struct {
				Clones map[string]string `json:"clones"`
				Vec    struct {
					PkHex  string `json:"pk_hex"`
					SigHex string `json:"sig_hex"`
					MsgHex string `json:"msg_hex"`
				} `json:"go_0x0113_vector"`
			} `json:"track5_beacon_clones"`
		} `json:"tracks"`
	}
	if err := json.Unmarshal(w13Bytes, &w13); err != nil {
		panic(err)
	}

	keyHex := strings.TrimPrefix(strings.TrimSpace(os.Getenv("XONE_5051_PRIVATE_KEY")), "0x")
	readOnly := keyHex == ""
	var privInt *big.Int
	if !readOnly {
		privInt = new(big.Int).SetBytes(mustHex(keyHex))
	}
	deployerAddr := w13.Accounts["deployer"]

	beaconAddr := w13.Contracts["UpgradeableBeacon"].Address
	implV2Addr := w13.Contracts["CounterImplV2"].Address
	cloneA := w13.Tracks.Track5.Clones["cloneA"]
	cloneB := w13.Tracks.Track5.Clones["cloneB"]
	cloneC := w13.Tracks.Track5.Clones["cloneC"]

	// 1. Query eth_chainId and eth_blockNumber
	cidHex, err := rpcString("eth_chainId", []any{})
	if err != nil {
		panic(err)
	}
	blkHex, err := rpcString("eth_blockNumber", []any{})
	if err != nil {
		panic(err)
	}
	cidVal := parseHexU64(cidHex)
	blkVal := parseHexU64(blkHex)
	if cidVal != chainID {
		panic(fmt.Sprintf("unexpected chainId %d", cidVal))
	}
	fmt.Printf("[Go 1] eth_chainId=%s (%d) eth_blockNumber=%s (%d)\n", cidHex, cidVal, blkHex, blkVal)

	// 2. Read beacon.implementation() + cloneA/B/C version() & count()
	selImpl := selector("implementation()")
	selVer := selector("version()")
	selCnt := selector("count()")
	selInc := selector("increment()")

	gotImpl, _ := ethCallAddr(beaconAddr, selImpl)
	verA, _ := ethCallU256(cloneA, selVer)
	cntA, _ := ethCallU256(cloneA, selCnt)
	verB, _ := ethCallU256(cloneB, selVer)
	cntBBefore, _ := ethCallU256(cloneB, selCnt)
	verC, _ := ethCallU256(cloneC, selVer)
	cntC, _ := ethCallU256(cloneC, selCnt)
	if !strings.EqualFold(gotImpl, implV2Addr) {
		panic(fmt.Sprintf("beacon impl mismatch: %s vs %s", gotImpl, implV2Addr))
	}
	fmt.Printf("[Go 2] beacon.impl=%s cloneA=(v%d,cnt=%d) cloneB=(v%d,cnt=%d) cloneC=(v%d,cnt=%d)\n",
		gotImpl, verA.Uint64(), cntA.Uint64(), verB.Uint64(), cntBBefore.Uint64(), verC.Uint64(), cntC.Uint64())

	var txHash string
	var rcBlk, rcGasUsed, estGas uint64
	var cntBAfter, logNewCount, logVersion uint64
	var logCaller, topic0 string
	if readOnly {
		// Read-only mode: verify the recorded Go write transaction instead of sending a new one.
		var manifestGo struct {
			GoClientRunRecord struct {
				WriteTx struct {
					Tx     string `json:"tx"`
					EstGas uint64 `json:"estGas"`
				} `json:"write_tx"`
			} `json:"goClientRunRecord"`
		}
		if err := json.Unmarshal(manifestBytes, &manifestGo); err != nil {
			panic(err)
		}
		txHash = manifestGo.GoClientRunRecord.WriteTx.Tx
		estGas = manifestGo.GoClientRunRecord.WriteTx.EstGas
		rawRc, err := rpcCall("eth_getTransactionReceipt", []any{txHash})
		if err != nil || string(rawRc) == "null" {
			panic(fmt.Sprintf("recorded Go write tx receipt missing: %s", txHash))
		}
		var receipt struct {
			Status      string `json:"status"`
			BlockNumber string `json:"blockNumber"`
			GasUsed     string `json:"gasUsed"`
			To          string `json:"to"`
		}
		if err := json.Unmarshal(rawRc, &receipt); err != nil {
			panic(err)
		}
		if receipt.Status != "0x1" || !strings.EqualFold(receipt.To, cloneB) {
			panic(fmt.Sprintf("recorded Go write tx not successful on cloneB: status=%s to=%s", receipt.Status, receipt.To))
		}
		rcBlk = parseHexU64(receipt.BlockNumber)
		rcGasUsed = parseHexU64(receipt.GasUsed)
		cntBAfterBI, _ := ethCallU256(cloneB, selCnt)
		cntBAfter = cntBAfterBI.Uint64()
		topic0 = "0x" + hex.EncodeToString(func() []byte { h := keccak256([]byte("Incremented(address,uint256,uint256)")); return h[:] }())
		logsRaw, err := rpcCall("eth_getLogs", []any{map[string]any{
			"address":   cloneB,
			"fromBlock": receipt.BlockNumber,
			"toBlock":   receipt.BlockNumber,
			"topics":    []string{topic0},
		}})
		if err != nil {
			panic(err)
		}
		var logs []struct {
			Topics          []string `json:"topics"`
			Data            string   `json:"data"`
			TransactionHash string   `json:"transactionHash"`
		}
		if err := json.Unmarshal(logsRaw, &logs); err != nil {
			panic(err)
		}
		found := false
		for _, lg := range logs {
			if strings.EqualFold(lg.TransactionHash, txHash) {
				logCaller = "0x" + lg.Topics[1][26:]
				logData := mustHex(lg.Data)
				logNewCount = new(big.Int).SetBytes(logData[0:32]).Uint64()
				logVersion = new(big.Int).SetBytes(logData[32:64]).Uint64()
				found = true
			}
		}
		if !found || logNewCount != cntBAfter {
			panic("recorded Go write tx Incremented log missing or inconsistent")
		}
		fmt.Printf("[Go 3] read-only (XONE_5051_PRIVATE_KEY not set): recorded cloneB.increment() tx=%s blk=%d gasUsed=%d cloneB.count=%d | eth_getLogs decoded: caller=%s newCount=%d version=%d\n",
			txHash, rcBlk, rcGasUsed, cntBAfter, logCaller, logNewCount, logVersion)
	} else {
		// 3. Send live signed write tx from Go: cloneB.increment() (1 -> 11 under V2)
		nonceHex, err := rpcString("eth_getTransactionCount", []any{deployerAddr, "pending"})
		if err != nil {
			panic(err)
		}
		gpHex, err := rpcString("eth_gasPrice", []any{})
		if err != nil {
			panic(err)
		}
		estHex, err := rpcString("eth_estimateGas", []any{map[string]string{
			"from": deployerAddr,
			"to":   cloneB,
			"data": selInc,
		}})
		if err != nil {
			panic(err)
		}
		nonce := parseHexU64(nonceHex)
		gp := new(big.Int).SetBytes(mustHex(gpHex))
		estGas = parseHexU64(estHex)
		gasLimit := estGas + 30000

		rawTx := signEIP155Tx(privInt, nonce, gp, gasLimit, mustHex(cloneB), bigZero, mustHex(selInc), chainID)
		txHash, err = rpcString("eth_sendRawTransaction", []any{"0x" + hex.EncodeToString(rawTx)})
		if err != nil {
			panic(err)
		}
		fmt.Printf("[Go 3] sent cloneB.increment() tx=%s (nonce=%d estGas=%d)\n", txHash, nonce, estGas)

		var receipt struct {
			Status      string `json:"status"`
			BlockNumber string `json:"blockNumber"`
			GasUsed     string `json:"gasUsed"`
		}
		for i := 0; i < 60; i++ {
			rawRc, err := rpcCall("eth_getTransactionReceipt", []any{txHash})
			if err == nil && string(rawRc) != "null" {
				if err := json.Unmarshal(rawRc, &receipt); err != nil {
					panic(err)
				}
				break
			}
			time.Sleep(1 * time.Second)
		}
		if receipt.Status != "0x1" {
			panic(fmt.Sprintf("tx failed: status=%s", receipt.Status))
		}
		rcBlk = parseHexU64(receipt.BlockNumber)
		rcGasUsed = parseHexU64(receipt.GasUsed)

		cntBAfterBI, _ := ethCallU256(cloneB, selCnt)
		cntBAfter = cntBAfterBI.Uint64()
		if cntBAfter != cntBBefore.Uint64()+10 {
			panic(fmt.Sprintf("cloneB count mismatch: before=%d after=%d", cntBBefore.Uint64(), cntBAfter))
		}

		t0 := keccak256([]byte("Incremented(address,uint256,uint256)"))
		topic0 = "0x" + hex.EncodeToString(t0[:])
		logsRaw, err := rpcCall("eth_getLogs", []any{map[string]any{
			"address":   cloneB,
			"fromBlock": receipt.BlockNumber,
			"toBlock":   receipt.BlockNumber,
			"topics":    []string{topic0},
		}})
		if err != nil {
			panic(err)
		}
		var logs []struct {
			Address         string   `json:"address"`
			Topics          []string `json:"topics"`
			Data            string   `json:"data"`
			TransactionHash string   `json:"transactionHash"`
		}
		if err := json.Unmarshal(logsRaw, &logs); err != nil || len(logs) == 0 {
			panic(fmt.Sprintf("expected Incremented log, got %s", string(logsRaw)))
		}
		logCaller = "0x" + logs[0].Topics[1][26:]
		logData := mustHex(logs[0].Data)
		logNewCount = new(big.Int).SetBytes(logData[0:32]).Uint64()
		logVersion = new(big.Int).SetBytes(logData[32:64]).Uint64()
		fmt.Printf("[Go 3] mined blk=%d gasUsed=%d cloneB.count: %d->%d | eth_getLogs decoded: caller=%s newCount=%d version=%d\n",
			rcBlk, rcGasUsed, cntBBefore.Uint64(), cntBAfter, logCaller, logNewCount, logVersion)

	}

	// 4. Direct precompile 0x0113 (ML-DSA-65) eth_call: valid -> 1, tampered -> 0
	pk := mustHex(w13.Tracks.Track5.Vec.PkHex)
	sig := mustHex(w13.Tracks.Track5.Vec.SigHex)
	msg := mustHex(w13.Tracks.Track5.Vec.MsgHex)
	validInput := append(append(append([]byte{}, pk...), sig...), msg...)
	tamperedSig := append([]byte{}, sig...)
	tamperedSig[0] ^= 0xff
	tamperedInput := append(append(append([]byte{}, pk...), tamperedSig...), msg...)

	precompile := "0x0000000000000000000000000000000000000113"
	validRes, err := ethCallU256(precompile, "0x"+hex.EncodeToString(validInput))
	if err != nil || validRes.Uint64() != 1 {
		panic(fmt.Sprintf("0x0113 valid failed: res=%v err=%v", validRes, err))
	}
	tamperedRes, err := ethCallU256(precompile, "0x"+hex.EncodeToString(tamperedInput))
	if err != nil || tamperedRes.Uint64() != 0 {
		panic(fmt.Sprintf("0x0113 tampered failed: res=%v err=%v", tamperedRes, err))
	}
	fmt.Printf("[Go 4] direct 0x0113 precompile eth_call: valid=%d tampered=%d (inputBytes=%d)\n",
		validRes.Uint64(), tamperedRes.Uint64(), len(validInput))

	outObj := map[string]any{
		"mode": func() string {
			if readOnly {
				return "read-only"
			}
			return "write"
		}(),
		"verified_date":         "2026-12-19",
		"go_version":            "go1.27.3",
		"rpc":                   rpcURL,
		"chain_id":              cidVal,
		"head_block_at_start":   blkVal,
		"beacon_implementation": gotImpl,
		"cloneA_state":          map[string]uint64{"version": verA.Uint64(), "count": cntA.Uint64()},
		"cloneB_before":         map[string]uint64{"version": verB.Uint64(), "count": cntBBefore.Uint64()},
		"cloneB_after":          map[string]uint64{"version": verB.Uint64(), "count": cntBAfter},
		"cloneC_state":          map[string]uint64{"version": verC.Uint64(), "count": cntC.Uint64()},
		"write_tx": map[string]any{
			"tx":           txHash,
			"block":        rcBlk,
			"status":       1,
			"estGas":       estGas,
			"gasUsed":      rcGasUsed,
			"estMinusUsed": int64(estGas) - int64(rcGasUsed),
		},
		"decoded_log": map[string]any{
			"topic0":   topic0,
			"caller":   logCaller,
			"newCount": logNewCount,
			"version":  logVersion,
		},
		"precompile_0x0113": map[string]any{
			"input_bytes": len(validInput),
			"valid":       validRes.Uint64(),
			"tampered":    tamperedRes.Uint64(),
		},
	}
	outBytes, _ := json.MarshalIndent(outObj, "", "  ")
	fmt.Println(string(outBytes))
	fmt.Println("=== Go Live Client Workflow PASS ===")
}
