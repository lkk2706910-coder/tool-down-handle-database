<%@ Page Language="C#" %>
<%@ Import Namespace="System" %>
<%@ Import Namespace="System.IO" %>
<%@ Import Namespace="System.Text.RegularExpressions" %>
<script runat="server">

// Tool Manual 的 PDF 檔案存放 — 檔案存到本資料夾下的 manuals\ 子資料夾。
//   POST  (body = PDF 原始位元組)      : 上傳, 回 {"ok":true,"url":"manuals/xxx.pdf","size":N}
//   POST  ?op=delete&file=xxx.pdf      : 刪除先前上傳的檔案
//
// 安全: 需登入 (與 ai_proxy.aspx 相同, 未登入回 {"ok":false,"error":"needLogin"});
//       只收 PDF (檢查檔頭 %PDF-); 檔名一律由伺服器產生, 不採用使用者提供的檔名;
//       刪除時檔名需符合伺服器產生的格式, 無法指到 manuals\ 以外。
// 佈署: IIS 應用程式集區身分需對本資料夾有「修改/寫入」權限 (與 data_store.aspx 相同)。
//       ASP.NET 預設只收 4MB, IIS 預設 30MB — 上限請見 web.config.sample 的
//       httpRuntime maxRequestLength 與 requestLimits maxAllowedContentLength。

const int MaxBytes = 50 * 1024 * 1024;   // 單檔上限 50MB (需 <= web.config 的上限)

void WriteJson(int status, string json)
{
    Response.StatusCode = status;
    Response.ContentType = "application/json; charset=utf-8";
    Response.Write(json);
}

string Safe(string s)
{
    return (s ?? "").Replace("\\", "\\\\").Replace("\"", "\\\"").Replace("\n", " ").Replace("\r", " ");
}

void Page_Load(object sender, EventArgs e)
{
    Response.Clear();
    try
    {
        if (!Request.IsAuthenticated)
        {
            WriteJson(200, "{\"ok\":false,\"error\":\"needLogin\"}");
            Response.End();
            return;
        }
        if (Request.HttpMethod.ToUpperInvariant() != "POST")
        {
            WriteJson(405, "{\"ok\":false,\"error\":\"method not allowed\"}");
            Response.End();
            return;
        }

        string dir = Server.MapPath("manuals");
        string op = (Request.QueryString["op"] ?? "upload").Trim().ToLowerInvariant();

        if (op == "delete")
        {
            string file = (Request.QueryString["file"] ?? "").Trim();
            if (!Regex.IsMatch(file, "^[0-9]{8}_[0-9]{6}_[0-9a-f]{8}\\.pdf$"))
                throw new Exception("非法的檔名");
            string target = Path.Combine(dir, file);
            if (File.Exists(target)) File.Delete(target);
            WriteJson(200, "{\"ok\":true}");
        }
        else if (op == "upload")
        {
            if (Request.ContentLength > MaxBytes)
                throw new Exception("檔案超過上限 " + (MaxBytes / 1024 / 1024) + "MB");

            byte[] bytes;
            using (MemoryStream ms = new MemoryStream())
            {
                Request.InputStream.CopyTo(ms);
                bytes = ms.ToArray();
            }
            if (bytes.Length == 0) throw new Exception("沒有收到檔案內容");
            if (bytes.Length > MaxBytes) throw new Exception("檔案超過上限 " + (MaxBytes / 1024 / 1024) + "MB");

            // 檔頭必須是 %PDF- (規格允許前面有少量雜訊, 檢查前 1024 bytes)
            bool isPdf = false;
            int scan = Math.Min(bytes.Length - 5, 1024);
            for (int i = 0; i <= scan && !isPdf; i++)
                isPdf = bytes[i] == 0x25 && bytes[i + 1] == 0x50 && bytes[i + 2] == 0x44 && bytes[i + 3] == 0x46 && bytes[i + 4] == 0x2D;
            if (!isPdf) throw new Exception("不是 PDF 檔");

            Directory.CreateDirectory(dir);
            string name = DateTime.Now.ToString("yyyyMMdd_HHmmss") + "_" + Guid.NewGuid().ToString("N").Substring(0, 8) + ".pdf";
            string tmp = Path.Combine(dir, name + ".tmp");
            File.WriteAllBytes(tmp, bytes);
            File.Move(tmp, Path.Combine(dir, name));

            WriteJson(200, "{\"ok\":true,\"url\":\"manuals/" + name + "\",\"size\":" + bytes.Length + "}");
        }
        else
        {
            WriteJson(400, "{\"ok\":false,\"error\":\"unknown op\"}");
        }
    }
    catch (System.Threading.ThreadAbortException) { throw; }
    catch (Exception ex)
    {
        WriteJson(500, "{\"ok\":false,\"error\":\"" + Safe(ex.Message) + "\"}");
    }
    Response.End();
}

</script>
