using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace GoSchool.Api.Controllers;

[ApiController]
[Route("api/uploads")]
[Authorize]
[AllowSuspended]
public class UploadsController(IWebHostEnvironment env, IConfiguration config, IHttpClientFactory http) : ControllerBase
{
    [HttpPost]
    [RequestSizeLimit(5 * 1024 * 1024)]
    public async Task<IActionResult> Upload(IFormFile file)
    {
        var ext = Path.GetExtension(file.FileName).ToLowerInvariant();
        if (ext is not (".jpg" or ".jpeg" or ".png" or ".webp" or ".pdf"))
            return BadRequest(new { message = "Only jpg, png, webp or pdf files are allowed" });

        var cloud = config.GetSection("Cloudinary");
        if (!string.IsNullOrWhiteSpace(cloud["CloudName"])) return await ToCloudinary(file, cloud);

        // shortcut: without Cloudinary settings files land on this server's disk under wwwroot/uploads; fine for local development only
        var dir = Path.Combine(env.WebRootPath, "uploads");
        Directory.CreateDirectory(dir);
        var name = $"{Guid.NewGuid():N}{ext}";
        await using (var stream = System.IO.File.Create(Path.Combine(dir, name)))
        {
            await file.CopyToAsync(stream);
        }
        return Ok(new { url = $"{Request.Scheme}://{Request.Host}/uploads/{name}" });
    }

    // Signed upload: the API secret never leaves this server, so the apps cannot upload to the account directly.
    private async Task<IActionResult> ToCloudinary(IFormFile file, IConfigurationSection cloud)
    {
        var folder = cloud["Folder"] ?? "GoSchoolLK";
        var timestamp = DateTimeOffset.UtcNow.ToUnixTimeSeconds().ToString();
        // Cloudinary signs the non-file parameters in alphabetical order, with the secret appended.
        var signature = Convert.ToHexStringLower(SHA1.HashData(Encoding.UTF8.GetBytes($"folder={folder}&timestamp={timestamp}{cloud["ApiSecret"]}")));

        using var form = new MultipartFormDataContent
        {
            { new StreamContent(file.OpenReadStream()), "file", file.FileName },
            { new StringContent(cloud["ApiKey"] ?? ""), "api_key" },
            { new StringContent(folder), "folder" },
            { new StringContent(timestamp), "timestamp" },
            { new StringContent(signature), "signature" },
        };
        using var response = await http.CreateClient().PostAsync($"https://api.cloudinary.com/v1_1/{cloud["CloudName"]}/auto/upload", form);
        var json = await response.Content.ReadFromJsonAsync<JsonElement>();
        if (!response.IsSuccessStatusCode)
        {
            var reason = json.TryGetProperty("error", out var error) ? error.GetProperty("message").GetString() : response.ReasonPhrase;
            return StatusCode(StatusCodes.Status502BadGateway, new { message = $"Upload failed: {reason}" });
        }
        return Ok(new { url = json.GetProperty("secure_url").GetString() });
    }
}
