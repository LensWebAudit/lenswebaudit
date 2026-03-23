package httpclient

import (
	"context"
	"crypto/tls"
	"io"
	"net/http"
	"strings"
	"time"
)

// Client — аккуратный HTTP-клиент с таймаутом и ограничением размера ответа.
type Client struct {
	httpClient *http.Client
	maxBytes   int64
	userAgent  string
}

func New(timeout time.Duration, maxBytes int64, userAgent string, verifyTLS bool) *Client {
	tr := http.DefaultTransport.(*http.Transport).Clone()
	if !verifyTLS {
		tr.TLSClientConfig = &tls.Config{InsecureSkipVerify: true} // #nosec G402 (опционально для тестовых стендов)
	}
	hc := &http.Client{
		Timeout:   timeout,
		Transport: tr,
	}
	return &Client{httpClient: hc, maxBytes: maxBytes, userAgent: userAgent}
}

type ResponseLite struct {
	URL         string
	StatusCode  int
	Header      http.Header
	ContentType string
	Content     []byte
}

func (c *Client) Get(url string) (*ResponseLite, error) {
	return c.GetWithContext(context.Background(), url)
}

func (c *Client) GetWithContext(ctx context.Context, url string) (*ResponseLite, error) {
	req, err := http.NewRequestWithContext(ctxOrBackground(ctx), "GET", url, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", c.userAgent)
	req.Header.Set("Accept", "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
	req.Header.Set("Accept-Language", "ru,en;q=0.8")
	req.Header.Set("Connection", "close")

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()

	bodyReader := io.Reader(resp.Body)
	if c.maxBytes > 0 {
		bodyReader = io.LimitReader(resp.Body, c.maxBytes)
	}
	body, err := io.ReadAll(bodyReader)
	if err != nil {
		return nil, err
	}

	// копируем заголовки (http.Header — map[string][]string)
	hdr := resp.Header.Clone()
	ct := resp.Header.Get("Content-Type")

	return &ResponseLite{
		URL:         resp.Request.URL.String(),
		StatusCode:  resp.StatusCode,
		Header:      hdr,
		ContentType: ct,
		Content:     body,
	}, nil
}

func (c *Client) Head(url string) (finalURL string, status int, header http.Header, err error) {
	return c.HeadWithContext(context.Background(), url)
}

func (c *Client) HeadWithContext(ctx context.Context, url string) (finalURL string, status int, header http.Header, err error) {
	req, err := http.NewRequestWithContext(ctxOrBackground(ctx), "HEAD", url, nil)
	if err != nil {
		return "", 0, nil, err
	}
	req.Header.Set("User-Agent", c.userAgent)
	req.Header.Set("Connection", "close")

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return "", 0, nil, err
	}
	defer resp.Body.Close()

	return resp.Request.URL.String(), resp.StatusCode, resp.Header.Clone(), nil
}

func (c *Client) Do(method string, url string, body io.Reader) (*ResponseLite, error) {
	return c.DoWithContext(context.Background(), method, url, body)
}

func (c *Client) DoWithContext(ctx context.Context, method string, url string, body io.Reader) (*ResponseLite, error) {
	return c.DoWithHeadersWithContext(ctx, method, url, body, nil)
}

func (c *Client) DoWithHeadersWithContext(
	ctx context.Context,
	method string,
	url string,
	body io.Reader,
	headers http.Header,
) (*ResponseLite, error) {
	m := strings.ToUpper(strings.TrimSpace(method))
	if m == "" {
		m = "GET"
	}
	req, err := http.NewRequestWithContext(ctxOrBackground(ctx), m, url, body)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", c.userAgent)
	req.Header.Set("Connection", "close")
	for k, values := range headers {
		req.Header.Del(k)
		for _, value := range values {
			req.Header.Add(k, value)
		}
	}

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()

	bodyReader := io.Reader(resp.Body)
	if c.maxBytes > 0 {
		bodyReader = io.LimitReader(resp.Body, c.maxBytes)
	}
	content, err := io.ReadAll(bodyReader)
	if err != nil {
		return nil, err
	}
	hdr := resp.Header.Clone()
	ct := resp.Header.Get("Content-Type")

	return &ResponseLite{
		URL:         resp.Request.URL.String(),
		StatusCode:  resp.StatusCode,
		Header:      hdr,
		ContentType: ct,
		Content:     content,
	}, nil
}

// GetRaw — получить сырой ответ. Нужен для robots.txt (парсеру нужна *http.Response).
func (c *Client) GetRaw(url string) (*http.Response, error) {
	return c.GetRawWithContext(context.Background(), url)
}

func (c *Client) GetRawWithContext(ctx context.Context, url string) (*http.Response, error) {
	req, err := http.NewRequestWithContext(ctxOrBackground(ctx), "GET", url, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", c.userAgent)
	req.Header.Set("Connection", "close")
	return c.httpClient.Do(req)
}

func ctxOrBackground(ctx context.Context) context.Context {
	if ctx == nil {
		return context.Background()
	}
	return ctx
}
