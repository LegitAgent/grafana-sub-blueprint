
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpHandler;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.concurrent.Executors;
import java.util.logging.Level;
import java.util.logging.Logger;

public class TestServer {
    private static final Logger logger = Logger.getLogger("otel-logger");
    public static void main(String[] args) {
        try {
            // open port, 0.0.0.0 for wildcard connections
            HttpServer server = HttpServer.create(new InetSocketAddress("0.0.0.0", 8000), 0);
            server.createContext("/", new MyHandler()); // root
            // start server
            server.setExecutor(Executors.newVirtualThreadPerTaskExecutor());  // creates a virtual thread per task
            server.start();

            logger.info("Server is now running on port 8000: http://localhost:8000");
        } catch (IOException e) {
            logger.log(Level.SEVERE, "Error starting the application", e);
        }
    }

    // custom handler
    static class MyHandler implements HttpHandler {
        @Override 
        public void handle(HttpExchange exchange) {
            String method = exchange.getRequestMethod();
            String path = exchange.getRequestURI().getPath();
            
            logger.info(() -> String.format("Received %s request for %s", method, path));

            try {
                if (method.equals("GET")) {
                    if (path.equals("/")) {
                        sendResponse(exchange, 200, "Welcome to the Root Path!");
                        return;
                    }
                    if (path.equals("/hello-world")) {
                        sendResponse(exchange, 200, "Hello World!");
                        return;
                    }
                    if (path.equals("/get-notes")) {
                        StringBuilder response = new StringBuilder();
                        // test connection
                        String dbUrl = System.getenv("DB_URL");
                        String dbUser = System.getenv("DB_USER");
                        String dbPassword = System.getenv("DB_PASSWORD");
                        try (Connection connection = DriverManager.getConnection(dbUrl, dbUser, dbPassword)) {
                            String sql = "SELECT id, content FROM sample_table ORDER BY id";

                            try (PreparedStatement statement = connection.prepareStatement(sql);
                                ResultSet rows = statement.executeQuery()) {
                                // get all rows
                                while (rows.next()) {
                                    response.append(rows.getLong("id"))
                                            .append(": ")
                                            .append(rows.getString("content"))
                                            .append("\n");
                                }
                            }
                            sendResponse(exchange, 200, response.toString());
                        } catch (SQLException e) {
                            logger.log(Level.SEVERE, "Failed to retrieve notes", e);
                            sendResponse(exchange, 500, "Failed to retrieve notes\n");
                        }
                        return;
                    }
                }

                sendResponse(exchange, 404, "404 Not Found\n");
            } catch (IOException e) {
                logger.log(Level.SEVERE, "Server returned an error exception", e);
            }            
        }

        public void sendResponse(HttpExchange exchange, int statusCode, String response) throws IOException{
            byte[] utf8Response = response.getBytes(StandardCharsets.UTF_8); // standardized encoding system
    
            exchange.getResponseHeaders().set("Content-Type", "text/plain; charset=utf-8");
            exchange.sendResponseHeaders(statusCode, utf8Response.length);
            try(OutputStream os = exchange.getResponseBody()) {
                os.write(utf8Response);
            }
        }
    }
}